#[test_only]
module sigui::reputation_tests {
    use std::signer;
    use aptos_framework::account;
    use aptos_framework::timestamp;
    use sigui::agent_reputation;

    // Canonical error codes raised by agent_reputation via std::error.
    // (Constants in the module are private, so the tests spell out the codes.)
    const EALREADY_INITIALIZED: u64 = 0x80001; // already_exists(1)
    const ENOT_ORACLE: u64 = 0x50003;          // permission_denied(3)
    const EAGENT_NOT_FOUND: u64 = 0x60004;     // not_found(4)
    const EAGENT_ALREADY_EXISTS: u64 = 0x80005; // already_exists(5)
    const EAGENT_INACTIVE: u64 = 0x30006;      // invalid_state(6)
    const EDID_EMPTY: u64 = 0x10007;           // invalid_argument(7)
    const EZERO_DELTA: u64 = 0x10008;          // invalid_argument(8)

    /// Create the admin account (needed for event handles) and start the clock.
    fun setup(admin: &signer) {
        let _ = account::create_account_for_test(signer::address_of(admin));
        let framework = account::create_account_for_test(@0x1);
        timestamp::set_time_has_started_for_testing(&framework);
    }

    #[test(admin = @sigui)]
    public fun test_initialization(admin: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);
        let admin_addr = signer::address_of(admin);
        assert!(agent_reputation::total_agents(admin_addr) == 0, 1);
        assert!(agent_reputation::get_oracle(admin_addr) == admin_addr, 2);
    }

    #[test(admin = @sigui)]
    #[expected_failure(abort_code = EALREADY_INITIALIZED, location = sigui::agent_reputation)]
    public fun test_double_initialization_fails(admin: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);
        agent_reputation::initialize(admin);
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    public fun test_register_agent_defaults(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        let did = b"did:sigui:aptos:agent1";

        agent_reputation::register_agent(agent1, admin_addr, did);

        assert!(agent_reputation::total_agents(admin_addr) == 1, 1);
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 100, 2);
        assert!(agent_reputation::get_tier(admin_addr, agent1_addr) == 0, 3); // Bronze
        assert!(agent_reputation::is_active(admin_addr, agent1_addr), 4);
        assert!(agent_reputation::get_threat_count(admin_addr, agent1_addr) == 0, 5);
        assert!(agent_reputation::get_did(admin_addr, agent1_addr) == did, 6);
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EDID_EMPTY, location = sigui::agent_reputation)]
    public fun test_register_agent_rejects_empty_did(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);
        agent_reputation::register_agent(agent1, signer::address_of(admin), b"");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EAGENT_ALREADY_EXISTS, location = sigui::agent_reputation)]
    public fun test_register_agent_rejects_duplicate(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);
        let admin_addr = signer::address_of(admin);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    public fun test_update_reputation_tier_transitions(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");

        // 100 + 450 = 550 => Gold (lower bound 500)
        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 450, true, b"Good behavior");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 550, 1);
        assert!(agent_reputation::get_tier(admin_addr, agent1_addr) == 2, 2);

        // 550 - 100 = 450 => Silver (lower bound 250)
        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 100, false, b"Minor incident");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 450, 3);
        assert!(agent_reputation::get_tier(admin_addr, agent1_addr) == 1, 4);
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    public fun test_update_reputation_saturates(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");

        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 2_000_000, true, b"Cap");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 1_000_000, 1);
        assert!(agent_reputation::get_tier(admin_addr, agent1_addr) == 3, 2); // Platinum

        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 5_000_000, false, b"Floor");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 0, 3);
        assert!(agent_reputation::get_tier(admin_addr, agent1_addr) == 0, 4); // Bronze
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = ENOT_ORACLE, location = sigui::agent_reputation)]
    public fun test_unauthorized_reputation_update(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");

        // Agent1 cannot update its own reputation.
        agent_reputation::update_reputation(agent1, admin_addr, agent1_addr, 500, true, b"Hack");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EZERO_DELTA, location = sigui::agent_reputation)]
    public fun test_zero_delta_update_fails(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 0, true, b"Noop");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EAGENT_NOT_FOUND, location = sigui::agent_reputation)]
    public fun test_update_unknown_agent_fails(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);
        agent_reputation::update_reputation(
            admin,
            signer::address_of(admin),
            signer::address_of(agent1),
            10,
            true,
            b"Unknown"
        );
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    public fun test_slash_agent_and_reactivate(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");

        // 25% of 100 is slashed => 75, agent becomes inactive.
        agent_reputation::slash_agent(admin, admin_addr, agent1_addr, b"Malicious threat detected");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 75, 1);
        assert!(!agent_reputation::is_active(admin_addr, agent1_addr), 2);
        assert!(agent_reputation::get_threat_count(admin_addr, agent1_addr) == 1, 3);

        agent_reputation::reactivate_agent(admin, admin_addr, agent1_addr);
        assert!(agent_reputation::is_active(admin_addr, agent1_addr), 4);

        // Once reactivated, score updates work again.
        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 25, true, b"Recovered");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 100, 5);
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EAGENT_INACTIVE, location = sigui::agent_reputation)]
    public fun test_slash_inactive_agent_fails(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::slash_agent(admin, admin_addr, agent1_addr, b"First strike");
        agent_reputation::slash_agent(admin, admin_addr, agent1_addr, b"Second strike");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = EAGENT_INACTIVE, location = sigui::agent_reputation)]
    public fun test_update_inactive_agent_fails(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::slash_agent(admin, admin_addr, agent1_addr, b"Slashed");
        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 10, true, b"Blocked");
    }

    #[test(admin = @sigui, agent1 = @0x123)]
    #[expected_failure(abort_code = ENOT_ORACLE, location = sigui::agent_reputation)]
    public fun test_reactivate_unauthorized_fails(admin: &signer, agent1: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::reactivate_agent(agent1, admin_addr, agent1_addr);
    }

    #[test(admin = @sigui, agent1 = @0x123, new_oracle = @0x456)]
    public fun test_transfer_oracle(admin: &signer, agent1: &signer, new_oracle: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        let new_oracle_addr = signer::address_of(new_oracle);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");

        agent_reputation::transfer_oracle(admin, admin_addr, new_oracle_addr);
        assert!(agent_reputation::get_oracle(admin_addr) == new_oracle_addr, 1);

        // New oracle can now mutate reputation.
        agent_reputation::update_reputation(new_oracle, admin_addr, agent1_addr, 20, true, b"New oracle");
        assert!(agent_reputation::get_reputation(admin_addr, agent1_addr) == 120, 2);
    }

    #[test(admin = @sigui, agent1 = @0x123, new_oracle = @0x456)]
    #[expected_failure(abort_code = ENOT_ORACLE, location = sigui::agent_reputation)]
    public fun test_old_oracle_rejected_after_transfer(admin: &signer, agent1: &signer, new_oracle: &signer) {
        setup(admin);
        agent_reputation::initialize(admin);

        let admin_addr = signer::address_of(admin);
        let agent1_addr = signer::address_of(agent1);
        agent_reputation::register_agent(agent1, admin_addr, b"did:sigui:aptos:agent1");
        agent_reputation::transfer_oracle(admin, admin_addr, signer::address_of(new_oracle));

        agent_reputation::update_reputation(admin, admin_addr, agent1_addr, 20, true, b"Old oracle");
    }
}
