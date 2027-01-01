// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.20;

import {IThreatRegistry} from "./IThreatRegistry.sol";

/**
 * @title ThreatRegistry
 * @notice Reference Solidity implementation of ERC-8259 IThreatRegistry.
 * @dev Enforces:
 *      - Strict role separation between governance, security oracles, and incident resolvers.
 *      - Bounded incident lifecycle (`ACTIVE -> RETRACTED` and `ACTIVE -> RESOLVED`).
 *      - Subject agents cannot self-resolve their own incidents, even if they hold a role.
 *      - Bounded-loop attacker status and incident summary reads (MAX_ACTIVE_INCIDENTS_PER_AGENT = 32, invariant T7).
 *      - Bounds checking on `amountUSDC6`, `riskMilli` (0-1000), `layer` (1-4), and incident TTL (<= 90 days).
 */
contract ThreatRegistry is IThreatRegistry {
    uint256 public constant MAX_RISK_SCORE = 1000;
    uint8 public constant MIN_LAYER = 1;
    uint8 public constant MAX_LAYER = 4;
    uint256 public constant MAX_REPORTED_AMOUNT = 1_000_000_000_000;
    uint256 public constant MAX_INCIDENT_TTL = 90 days;
    uint256 public constant MAX_ACTIVE_INCIDENTS_PER_AGENT = 32;
    uint256 public incidentTTL = 30 days;

    address public governance;
    address public pendingGovernance;

    uint256 private _nextIncidentId = 1;

    mapping(address => bool) public isSecurityOracle;
    mapping(address => bool) public isResolver;

    mapping(uint256 => AttackRecord) private _records;
    mapping(address => uint256) private _activeCount;
    mapping(address => uint256) private _resolvedCount;
    mapping(address => uint256) private _retractedCount;
    mapping(address => uint256) private _totalAttacks;
    mapping(address => uint256) private _totalBlocked;
    mapping(address => uint256[]) private _activeIncidentIds;

    mapping(bytes32 => uint256) public patternRiskScore;

    event SecurityOracleUpdated(address indexed oracle, bool authorized);
    event ResolverUpdated(address indexed resolver, bool authorized);
    event IncidentTTLUpdated(uint256 previousTTL, uint256 newTTL);
    event GovernanceTransferInitiated(address indexed currentGovernance, address indexed pendingGovernance);
    event GovernanceTransferred(address indexed previousGovernance, address indexed newGovernance);

    error Unauthorized();
    error InvalidAddress();
    error InvalidRiskScore();
    error InvalidLayer();
    error IncidentNotFound();
    error IncidentNotActive();
    error SubjectCannotSelfResolve();
    error InvalidTTL();
    error AmountTooLarge();
    error TooManyActiveIncidents();

    modifier onlyGovernance() {
        if (msg.sender != governance) revert Unauthorized();
        _;
    }

    modifier onlySecurityOracle() {
        if (msg.sender != governance && !isSecurityOracle[msg.sender]) revert Unauthorized();
        _;
    }

    modifier onlyResolver() {
        if (msg.sender != governance && !isResolver[msg.sender]) revert Unauthorized();
        _;
    }

    constructor(address initialGovernance) {
        if (initialGovernance == address(0)) revert InvalidAddress();
        governance = initialGovernance;
    }

    // -------------------------------------------------------------------------
    // Governance & Role Management
    // -------------------------------------------------------------------------

    function setSecurityOracle(address oracle, bool authorized) external onlyGovernance {
        if (oracle == address(0)) revert InvalidAddress();
        isSecurityOracle[oracle] = authorized;
        emit SecurityOracleUpdated(oracle, authorized);
    }

    function setIncidentTTL(uint256 newTTL) external onlyGovernance {
        if (newTTL == 0 || newTTL > MAX_INCIDENT_TTL) revert InvalidTTL();
        uint256 previous = incidentTTL;
        incidentTTL = newTTL;
        emit IncidentTTLUpdated(previous, newTTL);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 || interfaceId == type(IThreatRegistry).interfaceId;
    }

    function setResolver(address resolver, bool authorized) external onlyGovernance {
        if (resolver == address(0)) revert InvalidAddress();
        isResolver[resolver] = authorized;
        emit ResolverUpdated(resolver, authorized);
    }

    function transferGovernance(address newGovernance) external onlyGovernance {
        if (newGovernance == address(0)) revert InvalidAddress();
        pendingGovernance = newGovernance;
        emit GovernanceTransferInitiated(governance, newGovernance);
    }

    function acceptGovernance() external {
        if (msg.sender != pendingGovernance) revert Unauthorized();
        address previous = governance;
        governance = pendingGovernance;
        pendingGovernance = address(0);
        emit GovernanceTransferred(previous, governance);
    }

    // -------------------------------------------------------------------------
    // IThreatRegistry
    // -------------------------------------------------------------------------

    function recordAttack(
        address agent,
        bytes32 pattern,
        uint256 amountUSDC6,
        uint256 riskMilli,
        uint8 layer
    ) external override onlySecurityOracle returns (uint256 incidentId) {
        if (agent == address(0)) revert InvalidAddress();
        if (riskMilli > MAX_RISK_SCORE) revert InvalidRiskScore();
        if (amountUSDC6 > MAX_REPORTED_AMOUNT) revert AmountTooLarge();
        if (layer < MIN_LAYER || layer > MAX_LAYER) revert InvalidLayer();

        _pruneExpired(agent);
        if (_activeIncidentIds[agent].length >= MAX_ACTIVE_INCIDENTS_PER_AGENT) revert TooManyActiveIncidents();
        incidentId = _nextIncidentId++;
        _records[incidentId] = AttackRecord({
            agentAddress: agent,
            patternHash: pattern,
            amountUSDC6: amountUSDC6,
            riskMilli: riskMilli,
            layer: layer,
            blockedAt: block.timestamp,
            expiresAt: block.timestamp + incidentTTL,
            reporter: msg.sender,
            status: IncidentStatus.ACTIVE
        });

        _activeCount[agent]++;
        _activeIncidentIds[agent].push(incidentId);
        _totalAttacks[agent]++;
        _totalBlocked[agent] += amountUSDC6;

        emit AttackBlocked(incidentId, agent, pattern, amountUSDC6, riskMilli, layer);
    }

    function retractAttack(uint256 incidentId, string calldata reason) external override {
        AttackRecord storage rec = _records[incidentId];
        if (rec.blockedAt == 0) revert IncidentNotFound();
        if (rec.status != IncidentStatus.ACTIVE || rec.expiresAt <= block.timestamp) revert IncidentNotActive();
        if (msg.sender != governance && (msg.sender != rec.reporter || !isSecurityOracle[msg.sender])) revert Unauthorized();

        rec.status = IncidentStatus.RETRACTED;
        _activeCount[rec.agentAddress]--;
        _retractedCount[rec.agentAddress]++;
        _totalBlocked[rec.agentAddress] -= rec.amountUSDC6;
        _removeActive(rec.agentAddress, incidentId);

        emit AttackRetracted(incidentId, rec.agentAddress, rec.reporter, reason);
    }

    function resolveAttack(uint256 incidentId, string calldata remediationURI) external override onlyResolver {
        AttackRecord storage rec = _records[incidentId];
        if (rec.blockedAt == 0) revert IncidentNotFound();
        if (rec.status != IncidentStatus.ACTIVE || rec.expiresAt <= block.timestamp) revert IncidentNotActive();
        if (msg.sender == rec.agentAddress) revert SubjectCannotSelfResolve();

        rec.status = IncidentStatus.RESOLVED;
        _activeCount[rec.agentAddress]--;
        _resolvedCount[rec.agentAddress]++;
        _removeActive(rec.agentAddress, incidentId);

        emit AttackResolved(incidentId, rec.agentAddress, msg.sender, remediationURI);
    }

    function shareThreatPattern(
        bytes32 pattern,
        uint256 riskScore,
        string calldata description
    ) external override onlySecurityOracle {
        if (riskScore > MAX_RISK_SCORE) revert InvalidRiskScore();
        patternRiskScore[pattern] = riskScore;
        emit ThreatPatternShared(pattern, msg.sender, riskScore, description);
    }

    function isKnownAttacker(address agent) public view override returns (bool) {
        uint256[] storage ids = _activeIncidentIds[agent];
        for (uint256 i; i < ids.length; ++i) {
            if (_records[ids[i]].expiresAt > block.timestamp) return true;
        }
        return false;
    }

    function isIncidentActive(uint256 incidentId) public view override returns (bool) {
        AttackRecord storage rec = _records[incidentId];
        return rec.blockedAt != 0 && rec.status == IncidentStatus.ACTIVE && rec.expiresAt > block.timestamp;
    }

    function pruneExpired(address agent) external {
        _pruneExpired(agent);
    }

    function _pruneExpired(address agent) private {
        uint256[] storage ids = _activeIncidentIds[agent];
        uint256 i;
        while (i < ids.length) {
            uint256 id = ids[i];
            AttackRecord storage rec = _records[id];
            if (rec.expiresAt <= block.timestamp) {
                _totalBlocked[agent] -= rec.amountUSDC6;
                _activeCount[agent]--;
                ids[i] = ids[ids.length - 1];
                ids.pop();
            } else { ++i; }
        }
    }

    function _removeActive(address agent, uint256 incidentId) private {
        uint256[] storage ids = _activeIncidentIds[agent];
        for (uint256 i; i < ids.length; ++i) {
            if (ids[i] == incidentId) {
                ids[i] = ids[ids.length - 1];
                ids.pop();
                return;
            }
        }
    }


    function hasActiveThreat(address agent) external view override returns (bool) {
        return isKnownAttacker(agent);
    }

    function getAttackRecord(uint256 incidentId) external view override returns (AttackRecord memory) {
        return _records[incidentId];
    }

    function getAgentAttackHistory(address agent)
        external
        view
        override
        returns (uint256 attackCount, uint256 totalBlocked)
    {
        return (_totalAttacks[agent], _effectiveTotalBlocked(agent));
    }

    function getIncidentSummary(address agent)
        external
        view
        override
        returns (uint256 active, uint256 resolved, uint256 retracted)
    {
        uint256 live;
        uint256[] storage ids = _activeIncidentIds[agent];
        for (uint256 i; i < ids.length; ++i) if (_records[ids[i]].expiresAt > block.timestamp) live++;
        return (live, _resolvedCount[agent], _retractedCount[agent]);
    }

    function _effectiveTotalBlocked(address agent) private view returns (uint256 total) {
        total = _totalBlocked[agent];
        uint256[] storage ids = _activeIncidentIds[agent];
        for (uint256 i; i < ids.length; ++i) {
            AttackRecord storage rec = _records[ids[i]];
            if (rec.expiresAt <= block.timestamp) total -= rec.amountUSDC6;
        }
    }

    function assessTransactionRisk(
        address agent,
        uint256,
        bytes32 action
    ) external view override returns (uint256) {
        if (isKnownAttacker(agent)) {
            return MAX_RISK_SCORE;
        }
        return patternRiskScore[action];
    }
}
