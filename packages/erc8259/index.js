/**
 * erc-8259
 * Standard Solidity interfaces, reference registry contracts, and Guard for ERC-8259 (AI Agent Identity & Threat Registry).
 */
module.exports = {
  AgentIdentityRegistry: require.resolve("./contracts/AgentIdentityRegistry.sol"),
  ThreatRegistry: require.resolve("./contracts/ThreatRegistry.sol"),
  ERC8259Guard: require.resolve("./contracts/ERC8259Guard.sol"),
  IAgentIdentityRegistry: require.resolve("./contracts/IAgentIdentityRegistry.sol"),
  IThreatRegistry: require.resolve("./contracts/IThreatRegistry.sol"),
  IRiskAssessment: require.resolve("./contracts/IRiskAssessment.sol"),
};
