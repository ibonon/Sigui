// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {AgentIdentityRegistry} from "../../packages/erc8259/contracts/AgentIdentityRegistry.sol";
import {ThreatRegistry} from "../../packages/erc8259/contracts/ThreatRegistry.sol";
import {ERC8259Guard} from "../../packages/erc8259/contracts/ERC8259Guard.sol";
import {IAgentIdentityRegistry} from "../../packages/erc8259/contracts/IAgentIdentityRegistry.sol";
import {IThreatRegistry} from "../../packages/erc8259/contracts/IThreatRegistry.sol";

interface VmRef {
    function warp(uint256 timestamp) external;
    function deal(address account, uint256 balance) external;
    function chainId(uint256 newChainId) external;
    function prank(address sender) external;
    function addr(uint256 privateKey) external pure returns (address);
    function sign(uint256 privateKey, bytes32 digest) external pure returns (uint8 v, bytes32 r, bytes32 s);
    function expectRevert(bytes4 revertData) external;
    function expectRevert(bytes calldata revertData) external;
}

contract GuardedVault is ERC8259Guard {
    constructor(address _threatRegistry, address _identityRegistry)
        ERC8259Guard(_threatRegistry, _identityRegistry)
    {}

    function safeAction() external onlySafeAgent returns (bool) {
        return true;
    }

    function verifiedAction() external onlyVerifiedAgent returns (bool) {
        return true;
    }

    function highTrustAction(uint16 threshold) external minTrustScore(threshold) returns (bool) {
        return true;
    }
}

contract ERC1271WalletMock {
    bytes4 internal constant MAGIC = 0x1626ba7e;
    bool public accept = true;
    function setAccept(bool value) external { accept = value; }
    function isValidSignature(bytes32, bytes calldata) external view returns (bytes4) {
        return accept ? MAGIC : bytes4(0xffffffff);
    }
}

contract ReferenceContractsTest {
    VmRef internal constant vm = VmRef(address(uint160(uint256(keccak256("hevm cheat code")))));

    AgentIdentityRegistry internal identity;
    ThreatRegistry internal threat;
    GuardedVault internal vault;

    address internal constant GOVERNANCE = address(0x1001);
    address internal constant VERIFIER = address(0x1002);
    address internal constant REP_ORACLE = address(0x1003);
    address internal constant SEC_ORACLE = address(0x1004);
    address internal constant RESOLVER = address(0x1005);
    address internal constant RELAYER = address(0x1006);
    address internal constant ATTACKER = address(0xBADC0DE);

    uint256 internal constant ALICE_PK = 0xA11CE01;
    uint256 internal constant BOB_PK = 0xB0B02;
    address internal alice;
    address internal bob;

    function setUp() public {
        vm.deal(address(this), 100 ether);
        vm.warp(1_800_000_000);
        alice = vm.addr(ALICE_PK);
        bob = vm.addr(BOB_PK);

        identity = new AgentIdentityRegistry(GOVERNANCE);
        threat = new ThreatRegistry(GOVERNANCE);
        vault = new GuardedVault(address(threat), address(identity));

        vm.prank(GOVERNANCE);
        identity.setVerifier(VERIFIER, true);
        vm.prank(GOVERNANCE);
        identity.setReputationOracle(REP_ORACLE, true);

        vm.prank(GOVERNANCE);
        threat.setSecurityOracle(SEC_ORACLE, true);
        vm.prank(GOVERNANCE);
        threat.setResolver(RESOLVER, true);
    }

    function _registerAliceDirect() internal returns (uint256) {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        vm.prank(alice);
        return identity.registerAgent(did, keccak256("alice_pk"), "ipfs://alice");
    }

    function _signRegister(
        uint256 pk,
        address agent,
        address relayer,
        string memory did,
        bytes32 pubKey,
        string memory uri,
        uint256 nonce,
        uint256 deadline
    ) internal view returns (bytes memory) {
        bytes32 digest = identity.hashRegisterAgent(agent, relayer, did, pubKey, uri, nonce, deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);
        return abi.encodePacked(r, s, v);
    }

    // -------------------------------------------------------------------------
    // Identity Registration & Anti-DID-Squatting
    // -------------------------------------------------------------------------

    function test_registerAgent_initializesTier0AndRep500() public {
        uint256 id = _registerAliceDirect();
        require(id == 1, "agentId must start at 1");

        string memory did = identity.formatAgentDID(block.chainid, alice);
        require(identity.getAgentByDID(did) == alice, "DID lookup mismatch");

        IAgentIdentityRegistry.AgentIdentity memory rec = identity.getAgentIdentity(alice);
        require(rec.isActive, "must be active");
        require(rec.verificationTier == 0, "must start at tier 0");
        require(rec.verificationExpiry == 0, "expiry must start at 0");
        require(rec.reputationScore == 500, "initial rep must be 500");
        require(!identity.isVerified(alice), "must not be verified");
        require(identity.getEffectiveTier(alice) == 0, "effective tier must be 0");
    }

    function test_registerAgent_preventsDIDFrontRunning() public {
        string memory aliceDID = identity.formatAgentDID(block.chainid, alice);
        vm.prank(ATTACKER);
        vm.expectRevert(AgentIdentityRegistry.InvalidDIDForAgent.selector);
        identity.registerAgent(aliceDID, keccak256("attacker"), "ipfs://evil");
    }

    function test_registerAgent_revertsOnEmptyDID() public {
        vm.prank(alice);
        vm.expectRevert(AgentIdentityRegistry.EmptyDID.selector);
        identity.registerAgent("", keccak256("k"), "ipfs://a");
    }

    // -------------------------------------------------------------------------
    // EIP-712 registerAgentFor
    // -------------------------------------------------------------------------

    function test_registerAgentFor_validSignatureSucceedsAndConsumesNonce() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        bytes32 pubKey = keccak256("alice_pk");
        string memory uri = "ipfs://alice";

        uint256 deadline = block.timestamp + 1 days;
        bytes memory sig = _signRegister(ALICE_PK, alice, RELAYER, did, pubKey, uri, 0, deadline);

        vm.prank(RELAYER);
        uint256 agentId = identity.registerAgentFor(alice, did, pubKey, uri, deadline, sig);
        require(agentId == 1, "agentId mismatch");
        require(identity.getAgentByDID(did) == alice, "DID owner mismatch");
        require(identity.nonces(alice) == 1, "nonce must increment");
    }

    function test_registerAgentFor_rejectsWrongRelayer() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        bytes memory sig = _signRegister(ALICE_PK, alice, RELAYER, did, keccak256("k"), "ipfs://a", 0, block.timestamp + 1 days);

        vm.prank(ATTACKER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, keccak256("k"), "ipfs://a", block.timestamp + 1 days, sig);
    }

    function test_registerAgentFor_rejectsWrongSigner() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        bytes memory sig = _signRegister(BOB_PK, alice, RELAYER, did, keccak256("k"), "ipfs://a", 0, block.timestamp + 1 days);

        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, keccak256("k"), "ipfs://a", block.timestamp + 1 days, sig);
    }

    function test_registerAgentFor_rejectsReplayAndMalleableSignature() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        bytes32 pubKey = keccak256("k");
        string memory uri = "ipfs://a";
        uint256 deadline = block.timestamp + 1 days;
        bytes memory sig = _signRegister(ALICE_PK, alice, RELAYER, did, pubKey, uri, 0, deadline);

        // Malleable s value (> SECP256K1_HALF_N)
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly {
            r := mload(add(sig, 32))
            s := mload(add(sig, 64))
            v := byte(0, mload(add(sig, 96)))
        }
        uint256 secp256k1N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;
        bytes32 malleableS = bytes32(secp256k1N - uint256(s));
        uint8 flippedV = v == 27 ? 28 : 27;
        bytes memory malleableSig = abi.encodePacked(r, malleableS, flippedV);

        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, pubKey, uri, block.timestamp + 1 days, malleableSig);

        // Valid registration succeeds
        vm.prank(RELAYER);
        identity.registerAgentFor(alice, did, pubKey, uri, deadline, sig);

        // Replay reverts
        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, pubKey, uri, deadline, sig);
    }

    // -------------------------------------------------------------------------
    // Role Separation, Expiry & T1/T2/T5/T8
    // -------------------------------------------------------------------------

    function test_roleSeparation_reputationOracleCannotChangeTier() public {
        _registerAliceDirect();

        vm.prank(REP_ORACLE);
        vm.expectRevert(AgentIdentityRegistry.Unauthorized.selector);
        identity.updateVerificationTier(alice, 3, 30 days);

        vm.prank(VERIFIER);
        vm.expectRevert(AgentIdentityRegistry.Unauthorized.selector);
        identity.updateReputationScore(alice, 700, "wrong role");

        vm.prank(REP_ORACLE);
        vm.expectRevert(AgentIdentityRegistry.InvalidScore.selector);
        identity.updateReputationScore(alice, 1001, "out of range");
    }

    function test_T1_T5_T8_expiryAndReputationIsolation() public {
        _registerAliceDirect();
        string memory bobDID = identity.formatAgentDID(block.chainid, bob);
        vm.prank(bob);
        identity.registerAgent(bobDID, keccak256("bob_pk"), "ipfs://bob");

        string memory origDID = identity.getAgentIdentity(alice).did;
        bytes32 origKey = identity.getAgentIdentity(alice).publicKey;

        vm.prank(VERIFIER);
        identity.updateVerificationTier(alice, 3, 100);
        uint256 end = identity.getAgentIdentity(alice).verificationExpiry;
        require(identity.isVerified(alice), "alice verified");
        require(identity.calculateTrustScore(alice) == 650, "500 + 150 = 650");

        // Exact expiry boundary is still valid
        vm.warp(end);
        require(identity.getEffectiveTier(alice) == 3, "valid at exact expiry");

        // One second past expiry: effective tier drops to 0
        vm.warp(end + 1);
        require(identity.getEffectiveTier(alice) == 0, "expired past boundary");
        require(!identity.isVerified(alice), "must not be verified after expiry");

        // Reputation update must NOT renew expiry or rebind identity (T1/T5/T8)
        vm.prank(REP_ORACLE);
        identity.updateReputationScore(alice, 720, "activity");
        vm.prank(REP_ORACLE);
        identity.updateReputationScore(bob, 720, "activity");

        IAgentIdentityRegistry.AgentIdentity memory afterRep = identity.getAgentIdentity(alice);
        require(keccak256(bytes(afterRep.did)) == keccak256(bytes(origDID)), "T1: did changed");
        require(afterRep.publicKey == origKey, "T1: publicKey changed");
        require(afterRep.verificationExpiry == end, "T5: expiry extended by reputation update");
        require(identity.calculateTrustScore(alice) == identity.calculateTrustScore(bob), "T8: expired tier leaked boost");
    }

    // -------------------------------------------------------------------------
    // Deactivation & Reactivation
    // -------------------------------------------------------------------------

    function test_deactivateAndReactivateLifecycle() public {
        _registerAliceDirect();

        vm.prank(VERIFIER);
        identity.updateVerificationTier(alice, 4, 100);
        uint256 end = identity.getAgentIdentity(alice).verificationExpiry;

        // Unauthorized cannot deactivate
        vm.prank(ATTACKER);
        vm.expectRevert(AgentIdentityRegistry.Unauthorized.selector);
        identity.deactivateAgent(alice);

        // Agent controller can self-deactivate
        vm.prank(alice);
        identity.deactivateAgent(alice);
        require(!identity.getAgentIdentity(alice).isActive, "must be inactive");
        require(identity.getEffectiveTier(alice) == 0, "inactive effective tier must be 0");
        require(!identity.isVerified(alice), "inactive must not be verified");
        require(identity.calculateTrustScore(alice) == 0, "inactive score must be 0");

        // Agent controller cannot self-reactivate; only governance can
        vm.prank(alice);
        vm.expectRevert(AgentIdentityRegistry.Unauthorized.selector);
        identity.reactivateAgent(alice);

        // Warp past expiry then reactivate: expired tier must NOT revive
        vm.warp(end + 10);
        vm.prank(GOVERNANCE);
        identity.reactivateAgent(alice);
        require(identity.getAgentIdentity(alice).isActive, "must be active again");
        require(identity.getEffectiveTier(alice) == 0, "expired tier must not revive");
        require(!identity.isVerified(alice), "must re-verify after expiry");
    }

    // -------------------------------------------------------------------------
    // ThreatRegistry Validation, Lifecycle & T7
    // -------------------------------------------------------------------------

    function test_threatRegistry_boundsAndRoleChecks() public {
        vm.prank(ATTACKER);
        vm.expectRevert(ThreatRegistry.Unauthorized.selector);
        threat.recordAttack(alice, keccak256("p"), 100, 500, 1);

        vm.prank(SEC_ORACLE);
        vm.expectRevert(ThreatRegistry.InvalidLayer.selector);
        threat.recordAttack(alice, keccak256("p"), 100, 500, 0);

        vm.prank(SEC_ORACLE);
        vm.expectRevert(ThreatRegistry.InvalidLayer.selector);
        threat.recordAttack(alice, keccak256("p"), 100, 500, 5);

        vm.prank(SEC_ORACLE);
        vm.expectRevert(ThreatRegistry.InvalidRiskScore.selector);
        threat.recordAttack(alice, keccak256("p"), 100, 1001, 2);
    }

    function test_threatRegistry_T7_andSubjectCannotSelfResolve() public {
        bytes32 pattern = keccak256("drain");

        // Give ATTACKER resolver role to verify subject check cannot be bypassed by role
        vm.prank(GOVERNANCE);
        threat.setResolver(ATTACKER, true);

        vm.prank(SEC_ORACLE);
        uint256 inc1 = threat.recordAttack(ATTACKER, pattern, 1_000_000, 900, 1);
        vm.prank(SEC_ORACLE);
        uint256 inc2 = threat.recordAttack(ATTACKER, pattern, 500_000, 800, 2);

        // Subject cannot self-resolve even though it holds RESOLVER role
        vm.prank(ATTACKER);
        vm.expectRevert(ThreatRegistry.SubjectCannotSelfResolve.selector);
        threat.resolveAttack(inc1, "ipfs://fake");

        // External resolver resolves inc1; T7 requires attacker flag to stay active
        vm.prank(RESOLVER);
        threat.resolveAttack(inc1, "ipfs://audit-1");
        require(threat.isKnownAttacker(ATTACKER), "T7: must remain flagged while inc2 active");

        // Reporter retracts inc2
        vm.prank(SEC_ORACLE);
        threat.retractAttack(inc2, "false positive");
        require(!threat.isKnownAttacker(ATTACKER), "flag cleared once no active incidents");

        (uint256 active, uint256 resolved, uint256 retracted) = threat.getIncidentSummary(ATTACKER);
        require(active == 0 && resolved == 1 && retracted == 1, "summary mismatch");

        (uint256 count, uint256 blocked) = threat.getAgentAttackHistory(ATTACKER);
        require(count == 2 && blocked == 1_000_000, "only retracted amount should be removed from blocked total");
    }

    // -------------------------------------------------------------------------
    // End-to-End ERC8259Guard Integration
    // -------------------------------------------------------------------------

    function test_ERC8259Guard_endToEnd() public {
        _registerAliceDirect();

        // Tier 0 agent: safeAction passes, verifiedAction reverts
        vm.prank(alice);
        require(vault.safeAction(), "safeAction should pass");

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259UnverifiedAgent.selector, alice));
        vault.verifiedAction();

        // Promote to Tier 2 (+100 => 600 trust score)
        vm.prank(VERIFIER);
        identity.updateVerificationTier(alice, 2, 100);

        vm.prank(alice);
        require(vault.verifiedAction(), "verifiedAction should pass");

        vm.prank(alice);
        require(vault.highTrustAction(600), "minTrustScore 600 should pass");

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259LowTrustScore.selector, alice, uint16(600), uint16(700)));
        vault.highTrustAction(700);

        // Active threat blocks all modifiers
        vm.prank(SEC_ORACLE);
        uint256 inc = threat.recordAttack(alice, keccak256("exploit"), 1000, 950, 3);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259BlockedMaliciousAgent.selector, alice));
        vault.safeAction();

        // Clear incident, then deactivate -> verifiedAction & highTrustAction revert
        vm.prank(SEC_ORACLE);
        threat.retractAttack(inc, "false positive");

        vm.prank(GOVERNANCE);
        identity.deactivateAgent(alice);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259UnverifiedAgent.selector, alice));
        vault.verifiedAction();

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259LowTrustScore.selector, alice, uint16(0), uint16(1)));
        vault.highTrustAction(1);
    }

    // -------------------------------------------------------------------------
    // 2-Step Governance Transfer & Pattern Risk
    // -------------------------------------------------------------------------

    function test_twoStepGovernanceAndAssessRisk() public {
        address newGov = address(0x9999);
        vm.prank(GOVERNANCE);
        identity.transferGovernance(newGov);

        vm.prank(ATTACKER);
        vm.expectRevert(AgentIdentityRegistry.Unauthorized.selector);
        identity.acceptGovernance();

        vm.prank(newGov);
        identity.acceptGovernance();
        require(identity.governance() == newGov, "governance did not transfer");

        bytes32 action = keccak256("flash_drain");
        vm.prank(SEC_ORACLE);
        threat.shareThreatPattern(action, 777, "Flash loan drain pattern");
        require(threat.assessTransactionRisk(alice, 1000, action) == 777, "pattern risk mismatch");
    }


    function test_guardRejectsZeroAndCodelessThreatAndMissingIdentity() public {
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259InvalidRegistry.selector, address(0)));
        new GuardedVault(address(0), address(identity));
        vm.expectRevert(abi.encodeWithSelector(ERC8259Guard.ERC8259InvalidRegistry.selector, address(0xdead)));
        new GuardedVault(address(0xdead), address(identity));
        GuardedVault noIdentity = new GuardedVault(address(threat), address(0));
        vm.prank(alice);
        vm.expectRevert(ERC8259Guard.ERC8259IdentityRegistryNotSet.selector);
        noIdentity.verifiedAction();
        vm.prank(alice);
        vm.expectRevert(ERC8259Guard.ERC8259IdentityRegistryNotSet.selector);
        noIdentity.highTrustAction(1);
    }

    function test_registerETHRevertsAndTierValidityBounded() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        vm.prank(alice);
        (bool ok,) = address(identity).call{value: 1}(abi.encodeCall(identity.registerAgent, (did, keccak256("a"), "")));
        require(!ok, "registerAgent accepted ETH");
        vm.prank(alice);
        identity.registerAgent(did, keccak256("a"), "");
        vm.prank(VERIFIER);
        vm.expectRevert(AgentIdentityRegistry.InvalidTier.selector);
        identity.updateVerificationTier(alice, 1, 0);
        vm.prank(VERIFIER);
        vm.expectRevert(AgentIdentityRegistry.InvalidTier.selector);
        identity.updateVerificationTier(alice, 1, 366 days);
        vm.prank(VERIFIER);
        (ok,) = address(identity).call{value: 1}(abi.encodeCall(identity.updateVerificationTier, (alice, 1, 1 days)));
        require(!ok, "updateVerificationTier accepted ETH");
        address bobAddr = vm.addr(BOB_PK);
        string memory bobDid = identity.formatAgentDID(block.chainid, bobAddr);
        uint256 deadline = block.timestamp + 1 days;
        bytes memory bobSig = _signRegister(BOB_PK, bobAddr, RELAYER, bobDid, keccak256("b"), "", 0, deadline);
        vm.deal(RELAYER, 1 ether);
        vm.prank(RELAYER);
        (ok,) = address(identity).call{value: 1}(
            abi.encodeCall(identity.registerAgentFor, (bobAddr, bobDid, keccak256("b"), "", deadline, bobSig))
        );
        require(!ok, "registerAgentFor accepted ETH");
    }

    function test_reactivateTierThreeClearsStoredVerification() public {
        _registerAliceDirect();
        vm.prank(VERIFIER);
        identity.updateVerificationTier(alice, 3, 30 days);
        vm.prank(alice);
        identity.deactivateAgent(alice);
        vm.prank(GOVERNANCE);
        identity.reactivateAgent(alice);
        IAgentIdentityRegistry.AgentIdentity memory rec = identity.getAgentIdentity(alice);
        require(rec.verificationTier == 0 && rec.verificationExpiry == 0, "stored tier not cleared");
        require(identity.getEffectiveTier(alice) == 0 && !identity.isVerified(alice), "reactivated agent verified");
    }

    function test_threatBoundsExpiryRetractionAndOracleRevocation() public {
        uint256 maxAmount = threat.MAX_REPORTED_AMOUNT();
        vm.expectRevert(ThreatRegistry.AmountTooLarge.selector);
        vm.prank(SEC_ORACLE);
        threat.recordAttack(alice, keccak256("x"), maxAmount + 1, 1, 1);
        vm.prank(SEC_ORACLE);
        uint256 incident = threat.recordAttack(alice, keccak256("x"), maxAmount, 1, 1);
        (uint256 count, uint256 blocked) = threat.getAgentAttackHistory(alice);
        require(count == 1 && blocked == maxAmount, "cap history mismatch");
        vm.prank(GOVERNANCE);
        threat.setSecurityOracle(SEC_ORACLE, false);
        vm.expectRevert(ThreatRegistry.Unauthorized.selector);
        vm.prank(SEC_ORACLE);
        threat.retractAttack(incident, "revoked");
        vm.prank(GOVERNANCE);
        threat.retractAttack(incident, "governance");
        (count, blocked) = threat.getAgentAttackHistory(alice);
        require(count == 1 && blocked == 0, "retraction should clear blocked");
        vm.prank(GOVERNANCE);
        threat.setSecurityOracle(SEC_ORACLE, true);
        vm.prank(SEC_ORACLE);
        uint256 next = threat.recordAttack(alice, keccak256("y"), 7, 2, 1);
        require(threat.isKnownAttacker(alice), "new incident unavailable");
        vm.warp(block.timestamp + 30 days + 1);
        require(!threat.isKnownAttacker(alice) && !threat.isIncidentActive(next), "expired incident still active");
        require(threat.assessTransactionRisk(alice, 0, keccak256("y")) == 0, "expired incident still causes risk");
        (count, blocked) = threat.getAgentAttackHistory(alice);
        require(count == 2 && blocked == 0, "expired amount not pruned from active total");
    }

    function test_registriesSupportERC165() public {
        require(identity.supportsInterface(0x01ffc9a7), "identity ERC165 missing");
        require(threat.supportsInterface(0x01ffc9a7), "threat ERC165 missing");
        require(identity.supportsInterface(type(IAgentIdentityRegistry).interfaceId), "identity interface missing");
        require(threat.supportsInterface(type(IThreatRegistry).interfaceId), "threat interface missing");
    }

    function test_registerAgentForRejectsExpiredAndWrongChainSignature() public {
        string memory did = identity.formatAgentDID(block.chainid, alice);
        uint256 expired = block.timestamp - 1;
        bytes memory sig = _signRegister(ALICE_PK, alice, RELAYER, did, keccak256("k"), "uri", 0, expired);
        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, keccak256("k"), "uri", expired, sig);

        uint256 deadline = block.timestamp + 1 days;
        sig = _signRegister(ALICE_PK, alice, RELAYER, did, keccak256("k"), "uri", 0, deadline);
        vm.chainId(block.chainid + 1);
        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(alice, did, keccak256("k"), "uri", deadline, sig);
    }

    function test_registerAgentForERC1271AcceptsAndRejectsContractWallet() public {
        ERC1271WalletMock wallet = new ERC1271WalletMock();
        string memory did = identity.formatAgentDID(block.chainid, address(wallet));
        uint256 deadline = block.timestamp + 1 days;
        vm.prank(RELAYER);
        identity.registerAgentFor(address(wallet), did, keccak256("k"), "uri", deadline, hex"1234");
        ERC1271WalletMock wallet2 = new ERC1271WalletMock();
        wallet2.setAccept(false);
        string memory did2 = identity.formatAgentDID(block.chainid, address(wallet2));
        vm.prank(RELAYER);
        vm.expectRevert(AgentIdentityRegistry.InvalidSignature.selector);
        identity.registerAgentFor(address(wallet2), did2, keccak256("k"), "uri", deadline, hex"1234");
    }
}
