// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.20;

import {IThreatRegistry} from "./IThreatRegistry.sol";
import {IAgentIdentityRegistry} from "./IAgentIdentityRegistry.sol";

/**
 * @title ERC8259Guard
 * @notice Plug-and-play security guard for DeFi protocols and smart contracts.
 * @dev This guard is defense-in-depth; registry governance and oracle trust remain consumer responsibilities.
 * 
 * Example usage:
 * 
 *   import "erc-8259/contracts/ERC8259Guard.sol";
 * 
 *   contract MyDeFiVault is ERC8259Guard {
 *       constructor(address _threatRegistry) 
 *           ERC8259Guard(_threatRegistry, address(0)) {}
 * 
 *       function executeTrade(uint256 amount) external onlySafeAgent {
 *           // Protected DeFi execution logic
 *       }
 *   }
 */
abstract contract ERC8259Guard {

    /// @notice Standard ERC-8259 Threat Registry endpoint
    IThreatRegistry public immutable threatRegistry;
    
    /// @notice Standard ERC-8259 Agent Identity Registry endpoint (optional)
    IAgentIdentityRegistry public immutable identityRegistry;

    error ERC8259BlockedMaliciousAgent(address agent);
    error ERC8259UnverifiedAgent(address agent);
    error ERC8259LowTrustScore(address agent, uint16 score, uint16 requiredScore);
    error ERC8259ThreatRegistryNotSet();
    error ERC8259IdentityRegistryNotSet();
    error ERC8259InvalidRegistry(address registry);

    /**
     * @param _threatRegistry Address of conformant ERC-8259 ThreatRegistry (must be a deployed contract)
     * @param _identityRegistry Address of conformant ERC-8259 IdentityRegistry (optional for onlySafeAgent; required for onlyVerifiedAgent/minTrustScore)
     */
    constructor(address _threatRegistry, address _identityRegistry) {
        if (_threatRegistry == address(0) || _threatRegistry.code.length == 0) revert ERC8259InvalidRegistry(_threatRegistry);
        if (_identityRegistry != address(0) && _identityRegistry.code.length == 0) revert ERC8259InvalidRegistry(_identityRegistry);
        threatRegistry = IThreatRegistry(_threatRegistry);
        identityRegistry = IAgentIdentityRegistry(_identityRegistry);
    }

    /**
     * @notice Reverts if the caller is flagged as a malicious attacker in the global registry.
     */
    modifier onlySafeAgent() {
        if (threatRegistry.isKnownAttacker(msg.sender)) {
            revert ERC8259BlockedMaliciousAgent(msg.sender);
        }
        _;
    }

    /**
     * @notice Reverts if the caller is not verified (Tier > 0) in the identity registry.
     */
    modifier onlyVerifiedAgent() {
        if (threatRegistry.isKnownAttacker(msg.sender)) {
            revert ERC8259BlockedMaliciousAgent(msg.sender);
        }
        if (address(identityRegistry) == address(0)) revert ERC8259IdentityRegistryNotSet();
        if (!identityRegistry.isVerified(msg.sender)) {
            revert ERC8259UnverifiedAgent(msg.sender);
        }
        _;
    }

    /**
     * @notice Enforces a minimum trust score threshold (0-1000 basis points).
     */
    modifier minTrustScore(uint16 threshold) {
        if (threatRegistry.isKnownAttacker(msg.sender)) {
            revert ERC8259BlockedMaliciousAgent(msg.sender);
        }
        if (address(identityRegistry) == address(0)) revert ERC8259IdentityRegistryNotSet();
        {
            uint16 score = identityRegistry.calculateTrustScore(msg.sender);
            if (score < threshold) {
                revert ERC8259LowTrustScore(msg.sender, score, threshold);
            }
        }
        _;
    }
}
