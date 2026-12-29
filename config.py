"""
Sigui v3.0 — Configuration
Pydantic Settings with dotenv loading
"""

from typing import Optional

from pydantic import AliasChoices, Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    # ─── Circle ───────────────────────────────────────────────────────────────
    circle_api_key: str = Field(default="demo_key")
    sigui_wallet_id: str = Field(default="demo_wallet_id")
    sigui_wallet_address: str = Field(default="0xSigui000000000000000000000000000000")
    payer_wallet_id: str = Field(default="demo_payer_wallet_id")
    payer_wallet_address: str = Field(default="")
    attacker_wallet_id: str = Field(default="demo_attacker_wallet_id")
    attacker_wallet_address: str = Field(default="")
    monitor_wallet_id: str = Field(default="demo_monitor_wallet_id")
    monitor_wallet_address: str = Field(default="")
    learner_wallet_id: str = Field(default="demo_learner_wallet_id")
    learner_wallet_address: str = Field(default="")
    grayzone_wallet_id: str = Field(default="demo_grayzone_wallet_id")
    grayzone_wallet_address: str = Field(default="")

    # ─── Arc Testnet ──────────────────────────────────────────────────────────
    arc_rpc_url: str = Field(default="https://rpc.arc-testnet.network")
    arc_chain_id: int = Field(default=1234)
    # Arc USDC has TWO interfaces (source: https://docs.arc.network/arc/references/contract-addresses):
    #   • Native gas token  → 18 decimals, no contract address needed (tx.value)
    #   • ERC-20 interface  →  6 decimals, address: 0x3600000000000000000000000000000000000000
    # Leave arc_usdc_token_address empty to use the native path (recommended for x402 payments).
    # Set it to 0x3600000000000000000000000000000000000000 to use the ERC-20 interface instead.
    arc_usdc_token_address: str = Field(default="")
    arc_usdc_decimals: int = Field(default=18)

    # Arc Testnet block explorer — used in demo/report for onchain proof links
    arc_explorer_url: str = Field(default="https://testnet.arcscan.app")
    # ThreatRegistry smart contract (deployed by scripts/deploy_contract.py)
    # Leave empty until deployed. Set after running: python scripts/deploy_contract.py
    threat_registry_address: str = Field(default="")
    arc_signer_private_key: str = Field(default="")
    arc_signer_address: str = Field(default="")
    arc_receipt_timeout_s: int = Field(default=30)
    arc_required_confirmations: int = Field(default=1)

    # ─── Anthropic ────────────────────────────────────────────────────────────
    anthropic_api_key: str = Field(default="demo_key")
    decision_ai_enabled: bool = Field(default=True)
    # FIX #21: corrected model name — 'claude-sonnet-4-20250514' does not exist in
    # the Anthropic API and would cause 400 errors on every escalation call.
    decision_ai_model: str = Field(default="claude-sonnet-4-5")
    decision_ai_timeout_s: int = Field(default=3)
    crewai_enabled: bool = Field(default=True)

    # ─── Sigui Pricing ────────────────────────────────────────────────────
    sigui_eval_price_usdc: float = Field(default=0.001)
    sigui_escalate_price_usdc: float = Field(default=0.003)
    claude_cost_per_escalation: float = Field(default=0.0006)

    # ─── Sigui P0 Pricing & Chains ────────────────────────────────────────────
    # Pricing proportionnel PRD: max(min_eval_price, amount * eval_rate)
    # Surcharge vision appliquée aux évaluations élevées.
    min_eval_price_usdc: float = Field(default=0.001)
    eval_price_rate: float = Field(default=0.0005)
    vision_fee_usdc: float = Field(default=0.0002)
    vision_fee_threshold_usdc: float = Field(default=0.01)
    default_chain: str = Field(default="arc")
    supported_chains_csv: str = Field(default="arc,ethereum,solana")

    # ─── Sigui P2 Lebe (Escalation Engine — Qwen2.5 AMD MI300X) ─────────────
    # Qwen2.5-3B served via vLLM ROCm on AMD MI300X.
    # Falls back to Claude if endpoint is unreachable and lebe_fallback_to_claude=True.
    lebe_enabled: bool = Field(default=True)
    lebe_endpoint: str = Field(default="http://134.199.201.220:8001/v1/chat/completions")
    lebe_model_name: str = Field(default="lebe")
    lebe_api_key: str = Field(default="sigui-key")
    lebe_timeout_s: float = Field(default=4.0)
    lebe_mock_mode: bool = Field(default=False)
    # If True, Claude is used as fallback when Lebe is unreachable.
    lebe_fallback_to_claude: bool = Field(default=True)

    # ─── Sigui P3 Hogonat On-Chain ────────────────────────────────────────────
    # Set HOGONAT_CONTRACT_ADDRESS to activate on-chain mode.
    # Leave empty to keep mock_mode=True (safe default for demo).
    hogonat_contract_address: str = Field(default="")
    # USDC token used for staking — defaults to Arc native USDC.
    hogonat_usdc_token_address: str = Field(default="0x3600000000000000000000000000000000000000")
    # USDC decimals for staking (6 for ERC-20 USDC, 18 for Arc native)
    hogonat_usdc_decimals: int = Field(default=6)

    # ─── Sigui P1 Vision + Kanaga ─────────────────────────────────────────────
    vision_enabled: bool = Field(default=True)
    vision_mock_mode: bool = Field(default=False)
    vision_timeout_s: float = Field(default=1.5)
    vision_endpoint: str = Field(default="http://134.199.201.220:8002/v1/chat/completions")
    vision_model_name: str = Field(default="Ibonon/imina_na_v2_lora")
    vision_confidence_block_threshold: float = Field(default=0.80)

    kanaga_enabled: bool = Field(default=True)
    kanaga_prefer_gpu: bool = Field(default=True)

    # ─── Sigui P3 Hogonat Governance ──────────────────────────────────────────
    hogonat_enabled: bool = Field(default=True)
    # mock_mode is auto-derived: True if hogonat_contract_address is empty.
    hogonat_mock_mode: bool = Field(default=True)
    hogonat_allow_threshold: float = Field(default=0.30)
    hogonat_block_threshold: float = Field(default=0.70)
    hogonat_initial_weights_csv: str = Field(default="0.40,0.30,0.30")
    hogonat_min_stake_usdc: float = Field(default=0.01)

    @property
    def hogonat_is_onchain(self) -> bool:
        """True when a real contract address is configured — activates on-chain mode."""
        return bool(self.hogonat_contract_address.strip())

    # ─── Database ─────────────────────────────────────────────────────────────
    db_path: str = Field(default="./db/sigui.db")

    # ─── API v2 Security ──────────────────────────────────────────────────────
    # Keys from SIGUI_API_KEYS (comma-separated) or SIGUI_API_KEY. No default key.
    sigui_api_keys: str = Field(
        default="",
        validation_alias=AliasChoices("SIGUI_API_KEYS", "SIGUI_API_KEY"),
    )
    rate_limit_per_min: int = Field(default=120)

    # ─── Demo Mode ────────────────────────────────────────────────────────────
    demo_mode: bool = Field(default=True)
    initial_balance_usdc: float = Field(default=0.60)

    # ─── Risk Thresholds ──────────────────────────────────────────────────────
    risk_allow_threshold: float = Field(default=0.35)
    risk_block_threshold: float = Field(default=0.65)

    # ─── Agent Loop ───────────────────────────────────────────────────────────
    agent_cycle_ms: int = Field(default=100)
    treasury_sync_interval_cycles: int = Field(default=30)
    memory_consolidate_interval_cycles: int = Field(default=600)
    ecosystem_base_url: str = Field(default="http://localhost:8000")
    ecosystem_metrics_path: str = Field(default="./ecosystem/metrics.json")
    demo_report_path: str = Field(default="./ecosystem/demo_report.json")

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # FIX #8: Validate that critical secrets are present when demo_mode is False.
    # This prevents the server from starting in production with empty/demo keys.
    @model_validator(mode="after")
    def _validate_production_keys(self) -> "Settings":
        if self.demo_mode:
            return self  # demo mode — no key validation required
        errors = []
        if not self.arc_signer_private_key:
            errors.append("ARC_SIGNER_PRIVATE_KEY is required when DEMO_MODE=false")
        if self.anthropic_api_key in ("", "demo_key"):
            errors.append("ANTHROPIC_API_KEY is required when DEMO_MODE=false")
        if self.circle_api_key in ("", "demo_key"):
            errors.append("CIRCLE_API_KEY is required when DEMO_MODE=false")
        if errors:
            raise ValueError(
                "Production configuration errors (set DEMO_MODE=true to bypass):\n"
                + "\n".join(f"  • {e}" for e in errors)
            )
        return self


settings = Settings()
