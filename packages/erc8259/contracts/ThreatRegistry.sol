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
 *      - O(1) attacker status and incident summary reads (bounded gas under spam, invariant T7).
 *      - Bounds checking on `riskMilli` (0-1000) and `layer` (1-4).
 */
contract ThreatRegistry is IThreatRegistry {
    uint256 public constant MAX_RISK_SCORE = 1000;
    uint8 public constant MIN_LAYER = 1;
    uint8 public constant MAX_LAYER = 4;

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

    mapping(bytes32 => uint256) public patternRiskScore;

    event SecurityOracleUpdated(address indexed oracle, bool authorized);
    event ResolverUpdated(address indexed resolver, bool authorized);
    event GovernanceTransferInitiated(address indexed currentGovernance, address indexed pendingGovernance);
    event GovernanceTransferred(address indexed previousGovernance, address indexed newGovernance);

    error Unauthorized();
    error InvalidAddress();
    error InvalidRiskScore();
    error InvalidLayer();
    error IncidentNotFound();
    error IncidentNotActive();
    error SubjectCannotSelfResolve();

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
        if (layer < MIN_LAYER || layer > MAX_LAYER) revert InvalidLayer();

        incidentId = _nextIncidentId++;
        _records[incidentId] = AttackRecord({
            agentAddress: agent,
            patternHash: pattern,
            amountUSDC6: amountUSDC6,
            riskMilli: riskMilli,
            layer: layer,
            blockedAt: block.timestamp,
            reporter: msg.sender,
            status: IncidentStatus.ACTIVE
        });

        _activeCount[agent]++;
        _totalAttacks[agent]++;
        _totalBlocked[agent] += amountUSDC6;

        emit AttackBlocked(incidentId, agent, pattern, amountUSDC6, riskMilli, layer);
    }

    function retractAttack(uint256 incidentId, string calldata reason) external override {
        AttackRecord storage rec = _records[incidentId];
        if (rec.blockedAt == 0) revert IncidentNotFound();
        if (rec.status != IncidentStatus.ACTIVE) revert IncidentNotActive();
        if (msg.sender != rec.reporter && msg.sender != governance) revert Unauthorized();

        rec.status = IncidentStatus.RETRACTED;
        _activeCount[rec.agentAddress]--;
        _retractedCount[rec.agentAddress]++;

        emit AttackRetracted(incidentId, rec.agentAddress, rec.reporter, reason);
    }

    function resolveAttack(uint256 incidentId, string calldata remediationURI) external override onlyResolver {
        AttackRecord storage rec = _records[incidentId];
        if (rec.blockedAt == 0) revert IncidentNotFound();
        if (rec.status != IncidentStatus.ACTIVE) revert IncidentNotActive();
        if (msg.sender == rec.agentAddress) revert SubjectCannotSelfResolve();

        rec.status = IncidentStatus.RESOLVED;
        _activeCount[rec.agentAddress]--;
        _resolvedCount[rec.agentAddress]++;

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
        return _activeCount[agent] > 0;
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
        return (_totalAttacks[agent], _totalBlocked[agent]);
    }

    function getIncidentSummary(address agent)
        external
        view
        override
        returns (uint256 active, uint256 resolved, uint256 retracted)
    {
        return (_activeCount[agent], _resolvedCount[agent], _retractedCount[agent]);
    }

    function assessTransactionRisk(
        address agent,
        uint256,
        bytes32 action
    ) external view override returns (uint256) {
        if (_activeCount[agent] > 0) {
            return MAX_RISK_SCORE;
        }
        return patternRiskScore[action];
    }
}
