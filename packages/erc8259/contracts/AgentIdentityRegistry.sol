// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.20;

import {IAgentIdentityRegistry} from "./IAgentIdentityRegistry.sol";

/**
 * @title AgentIdentityRegistry
 * @notice Reference Solidity implementation of ERC-8259 IAgentIdentityRegistry.
 * @dev Enforces:
 *      - Strict Tier 0 initialization on registration (no self-assigned verification tier).
 *      - Canonical DID binding: `did:agent:<chainId>:<lowercase 0x-prefixed address>`.
 *      - EIP-712 delegated registration (`registerAgentFor`) with relayer binding, per-agent nonce,
 *        and EIP-2 signature malleability checks.
 *      - Role separation between governance, verifiers, and reputation oracles (T1-T8 invariants).
 *      - Dynamic verification expiry and deactivation override in `getEffectiveTier`, `isVerified`,
 *        and `calculateTrustScore`.
 */
contract AgentIdentityRegistry is IAgentIdentityRegistry {
    uint16 public constant INITIAL_REPUTATION = 500;
    uint16 public constant MAX_REPUTATION = 1000;
    uint8 public constant MAX_TIER = 4;
    uint256 public constant MAX_VALIDITY_PERIOD = 365 days;
    bytes4 private constant ERC1271_MAGICVALUE = 0x1626ba7e;

    bytes32 private constant EIP712_DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 private constant DOMAIN_NAME_HASH = keccak256("ERC-8259 AgentIdentityRegistry");
    bytes32 private constant DOMAIN_VERSION_HASH = keccak256("1");

    bytes32 public constant REGISTER_AGENT_TYPEHASH = keccak256(
        "RegisterAgent(address agentAddress,address relayer,string did,bytes32 publicKey,string metadataURI,uint256 nonce,uint256 deadline)"
    );

    // Half curve order for secp256k1 (EIP-2 signature malleability guard)
    uint256 private constant SECP256K1_HALF_N =
        0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0;

    bytes16 private constant HEX_DIGITS = "0123456789abcdef";

    address public governance;
    address public pendingGovernance;

    uint256 private immutable _initialChainId;
    bytes32 private immutable _initialDomainSeparator;

    uint256 private _nextAgentId = 1;

    mapping(address => AgentIdentity) private _identities;
    mapping(string => address) private _didToAddress;
    mapping(address => uint256) public nonces;

    mapping(address => bool) public isVerifier;
    mapping(address => bool) public isReputationOracle;

    // Tier boost (in basis points) applied on top of reputationScore, capped at MAX_REPUTATION.
    uint16[5] public tierBoosts;

    /// @notice Implementation-level audit events for identity lifecycle separation (T3).
    event AgentDeactivated(address indexed agentAddress, address indexed caller);
    event AgentReactivated(address indexed agentAddress, address indexed caller);
    event VerifierUpdated(address indexed verifier, bool authorized);
    event ReputationOracleUpdated(address indexed oracle, bool authorized);
    event GovernanceTransferInitiated(address indexed currentGovernance, address indexed pendingGovernance);
    event GovernanceTransferred(address indexed previousGovernance, address indexed newGovernance);
    event TierBoostUpdated(uint8 indexed tier, uint16 boost);

    error Unauthorized();
    error InvalidAddress();
    error EmptyDID();
    error InvalidDIDForAgent();
    error AgentAlreadyRegistered();
    error DIDAlreadyRegistered();
    error AgentNotRegistered();
    error AgentInactive();
    error AgentAlreadyActive();
    error InvalidScore();
    error InvalidTier();
    error InvalidSignature();

    modifier onlyGovernance() {
        if (msg.sender != governance) revert Unauthorized();
        _;
    }

    modifier onlyVerifier() {
        if (msg.sender != governance && !isVerifier[msg.sender]) revert Unauthorized();
        _;
    }

    modifier onlyReputationOracle() {
        if (msg.sender != governance && !isReputationOracle[msg.sender]) revert Unauthorized();
        _;
    }

    constructor(address initialGovernance) {
        if (initialGovernance == address(0)) revert InvalidAddress();
        governance = initialGovernance;
        _initialChainId = block.chainid;
        _initialDomainSeparator = _buildDomainSeparator();

        tierBoosts = [uint16(0), uint16(50), uint16(100), uint16(150), uint16(200)];
    }

    // -------------------------------------------------------------------------
    // Governance & Role Management
    // -------------------------------------------------------------------------

    function setVerifier(address verifier, bool authorized) external onlyGovernance {
        if (verifier == address(0)) revert InvalidAddress();
        isVerifier[verifier] = authorized;
        emit VerifierUpdated(verifier, authorized);
    }

    function setReputationOracle(address oracle, bool authorized) external onlyGovernance {
        if (oracle == address(0)) revert InvalidAddress();
        isReputationOracle[oracle] = authorized;
        emit ReputationOracleUpdated(oracle, authorized);
    }

    function setTierBoost(uint8 tier, uint16 boost) external onlyGovernance {
        if (tier == 0 || tier > MAX_TIER) revert InvalidTier();
        if (boost > MAX_REPUTATION) revert InvalidScore();
        tierBoosts[tier] = boost;
        emit TierBoostUpdated(tier, boost);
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

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 || interfaceId == type(IAgentIdentityRegistry).interfaceId;
    }

    // -------------------------------------------------------------------------
    // EIP-712 Helpers
    // -------------------------------------------------------------------------

    function DOMAIN_SEPARATOR() public view returns (bytes32) {
        if (block.chainid == _initialChainId) {
            return _initialDomainSeparator;
        }
        return _buildDomainSeparator();
    }

    function hashRegisterAgent(
        address agentAddress,
        address relayer,
        string calldata did,
        bytes32 publicKey,
        string calldata metadataURI,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(
            abi.encode(
                REGISTER_AGENT_TYPEHASH,
                agentAddress,
                relayer,
                keccak256(bytes(did)),
                publicKey,
                keccak256(bytes(metadataURI)),
                nonce,
                deadline
            )
        );
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR(), structHash));
    }

    function formatAgentDID(uint256 chainId, address account) public pure returns (string memory) {
        return string(abi.encodePacked("did:agent:", _uintToString(chainId), ":", _addressToLowerHex(account)));
    }

    // -------------------------------------------------------------------------
    // IAgentIdentityRegistry
    // -------------------------------------------------------------------------

    function registerAgent(
        string calldata did,
        bytes32 publicKey,
        string calldata metadataURI
    ) external override returns (uint256 agentId) {
        return _register(msg.sender, did, publicKey, metadataURI);
    }

    function registerAgentFor(
        address agentAddress,
        string calldata did,
        bytes32 publicKey,
        string calldata metadataURI,
        uint256 deadline,
        bytes calldata signature
    ) external override returns (uint256 agentId) {
        if (agentAddress == address(0)) revert InvalidAddress();
        if (block.timestamp > deadline) revert InvalidSignature();
        uint256 currentNonce = nonces[agentAddress];
        bytes32 digest = hashRegisterAgent(agentAddress, msg.sender, did, publicKey, metadataURI, currentNonce, deadline);

        bool valid;
        if (agentAddress.code.length == 0) {
            valid = _recoverSigner(digest, signature) == agentAddress;
        } else {
            (bool success, bytes memory result) = agentAddress.staticcall(abi.encodeWithSignature("isValidSignature(bytes32,bytes)", digest, signature));
            valid = success && result.length >= 32 && abi.decode(result, (bytes4)) == ERC1271_MAGICVALUE;
        }
        if (!valid) revert InvalidSignature();

        nonces[agentAddress] = currentNonce + 1;
        return _register(agentAddress, did, publicKey, metadataURI);
    }

    function updateReputationScore(
        address agentAddress,
        uint16 newScore,
        string calldata updateReason
    ) external override onlyReputationOracle {
        AgentIdentity storage id = _identities[agentAddress];
        if (id.registrationTime == 0) revert AgentNotRegistered();
        if (!id.isActive) revert AgentInactive();
        if (newScore > MAX_REPUTATION) revert InvalidScore();

        uint16 oldScore = id.reputationScore;
        id.reputationScore = newScore;
        id.lastUpdate = block.timestamp;

        // T1/T5/T8: reputation updates MUST NOT modify did, publicKey, verificationTier, or verificationExpiry.
        emit ReputationScoreUpdated(id.did, oldScore, newScore, updateReason);
        emit AgentUpdated(id.did, newScore, id.verificationTier, block.timestamp);
    }

    function updateVerificationTier(
        address agentAddress,
        uint8 newTier,
        uint256 validityPeriod
    ) external override onlyVerifier {
        AgentIdentity storage id = _identities[agentAddress];
        if (id.registrationTime == 0) revert AgentNotRegistered();
        if (!id.isActive) revert AgentInactive();
        if (newTier > MAX_TIER) revert InvalidTier();
        if (newTier > 0 && (validityPeriod == 0 || validityPeriod > MAX_VALIDITY_PERIOD)) revert InvalidTier();

        uint8 oldTier = id.verificationTier;
        uint256 expiry = newTier == 0 ? 0 : block.timestamp + validityPeriod;

        id.verificationTier = newTier;
        id.verificationExpiry = expiry;
        id.lastUpdate = block.timestamp;

        emit VerificationTierUpdated(id.did, agentAddress, oldTier, newTier, expiry);
        emit AgentUpdated(id.did, id.reputationScore, newTier, block.timestamp);
    }

    function deactivateAgent(address agentAddress) external override {
        if (msg.sender != governance && msg.sender != agentAddress) revert Unauthorized();
        AgentIdentity storage id = _identities[agentAddress];
        if (id.registrationTime == 0) revert AgentNotRegistered();
        if (!id.isActive) revert AgentInactive();

        id.isActive = false;
        id.lastUpdate = block.timestamp;

        emit AgentDeactivated(agentAddress, msg.sender);
    }

    function reactivateAgent(address agentAddress) external override onlyGovernance {
        AgentIdentity storage id = _identities[agentAddress];
        if (id.registrationTime == 0) revert AgentNotRegistered();
        if (id.isActive) revert AgentAlreadyActive();

        id.isActive = true;
        id.verificationTier = 0;
        id.verificationExpiry = 0;
        id.lastUpdate = block.timestamp;

        // Reactivation does not rotate keys. Governance must verify controller/key integrity off-chain.
        // Verification must be explicitly re-issued after reactivation.
        emit AgentReactivated(agentAddress, msg.sender);
    }

    function getEffectiveTier(address agentAddress) public view override returns (uint8) {
        AgentIdentity storage id = _identities[agentAddress];
        if (!id.isActive || block.timestamp > id.verificationExpiry) {
            return 0;
        }
        return id.verificationTier;
    }

    function getAgentIdentity(address agentAddress) external view override returns (AgentIdentity memory) {
        return _identities[agentAddress];
    }

    function getAgentByDID(string calldata did) external view override returns (address) {
        return _didToAddress[did];
    }

    function isVerified(address agentAddress) external view override returns (bool) {
        return _identities[agentAddress].isActive && getEffectiveTier(agentAddress) > 0;
    }

    function calculateTrustScore(address agentAddress) external view override returns (uint16) {
        AgentIdentity storage id = _identities[agentAddress];
        if (!id.isActive) {
            return 0;
        }
        uint8 effectiveTier = getEffectiveTier(agentAddress);
        uint256 total = uint256(id.reputationScore) + uint256(tierBoosts[effectiveTier]);
        return uint16(total > MAX_REPUTATION ? MAX_REPUTATION : total);
    }

    // -------------------------------------------------------------------------
    // Internal Helpers
    // -------------------------------------------------------------------------

    function _register(
        address agentAddress,
        string calldata did,
        bytes32 publicKey,
        string calldata metadataURI
    ) internal returns (uint256 agentId) {
        if (bytes(did).length == 0) revert EmptyDID();
        if (_identities[agentAddress].registrationTime != 0) revert AgentAlreadyRegistered();
        if (_didToAddress[did] != address(0)) revert DIDAlreadyRegistered();

        string memory expectedDID = formatAgentDID(block.chainid, agentAddress);
        if (keccak256(bytes(did)) != keccak256(bytes(expectedDID))) {
            revert InvalidDIDForAgent();
        }

        agentId = _nextAgentId++;
        _didToAddress[did] = agentAddress;

        _identities[agentAddress] = AgentIdentity({
            did: did,
            publicKey: publicKey,
            verificationTier: 0,
            reputationScore: INITIAL_REPUTATION,
            registrationTime: block.timestamp,
            lastUpdate: block.timestamp,
            verificationExpiry: 0,
            metadataURI: metadataURI,
            isActive: true,
            totalTransactions: 0,
            successfulTransactions: 0
        });

        emit AgentRegistered(did, agentAddress, 0, INITIAL_REPUTATION, block.timestamp);
    }

    function _buildDomainSeparator() private view returns (bytes32) {
        return keccak256(
            abi.encode(EIP712_DOMAIN_TYPEHASH, DOMAIN_NAME_HASH, DOMAIN_VERSION_HASH, block.chainid, address(this))
        );
    }

    function _recoverSigner(bytes32 digest, bytes calldata signature) private pure returns (address) {
        if (signature.length != 65) return address(0);

        bytes32 r;
        bytes32 s;
        uint8 v;

        assembly ("memory-safe") {
            r := calldataload(signature.offset)
            s := calldataload(add(signature.offset, 32))
            v := byte(0, calldataload(add(signature.offset, 64)))
        }

        if (uint256(s) > SECP256K1_HALF_N) return address(0);
        if (v != 27 && v != 28) return address(0);

        return ecrecover(digest, v, r, s);
    }

    function _addressToLowerHex(address account) private pure returns (string memory) {
        bytes memory buffer = new bytes(42);
        buffer[0] = "0";
        buffer[1] = "x";
        uint160 value = uint160(account);
        for (uint256 i = 41; i > 1; i--) {
            buffer[i] = HEX_DIGITS[value & 0xf];
            value >>= 4;
        }
        return string(buffer);
    }

    function _uintToString(uint256 value) private pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        return string(buffer);
    }
}
