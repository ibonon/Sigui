#[test_only]
module sigui::threat_registry_tests {
    use std::signer;
    use aptos_framework::account;
    use aptos_framework::timestamp;
    use sigui::threat_registry;

    const ENOT_AUTHORIZED: u64 = 1;
    const ETHREAT_NOT_FOUND: u64 = 2;
    const EALREADY_VALIDATED: u64 = 3;
    const EORACLE_ALREADY_VALIDATED: u64 = 4;

    #[test(admin = @sigui, reporter = @0x999)]
    public fun test_initialize_and_report_threat(admin: &signer, reporter: &signer) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);

        let id = threat_registry::report_threat(reporter, admin_addr, 3, b"pattern-hash");
        assert!(id == 1, 1);
        assert!(threat_registry::get_threat_count(admin_addr) == 1, 2);
        assert!(!threat_registry::is_threat_validated(admin_addr, id), 3);
    }

    #[test(admin = @sigui, reporter = @0x999)]
    public fun test_report_threat_increments_ids(admin: &signer, reporter: &signer) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);

        let first = threat_registry::report_threat(reporter, admin_addr, 2, b"p1");
        let second = threat_registry::report_threat(reporter, admin_addr, 4, b"p2");
        assert!(first == 1, 1);
        assert!(second == 2, 2);
        assert!(threat_registry::get_threat_count(admin_addr) == 2, 3);
    }

    #[test(admin = @sigui, oracle1 = @0x101, oracle2 = @0x102, reporter = @0x999)]
    public fun test_requires_two_distinct_oracles(admin: &signer, oracle1: &signer, oracle2: &signer, reporter: &signer) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle1));
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle2));

        let id = threat_registry::report_threat(reporter, admin_addr, 3, b"hash");

        threat_registry::validate_threat(oracle1, admin_addr, id);
        assert!(!threat_registry::is_threat_validated(admin_addr, id), 1);

        threat_registry::validate_threat(oracle2, admin_addr, id);
        assert!(threat_registry::is_threat_validated(admin_addr, id), 2);
    }

    #[test(admin = @sigui, oracle1 = @0x101, reporter = @0x999)]
    #[expected_failure(abort_code = EORACLE_ALREADY_VALIDATED, location = sigui::threat_registry)]
    public fun test_same_oracle_cannot_validate_twice(admin: &signer, oracle1: &signer, reporter: &signer) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle1));
        let id = threat_registry::report_threat(reporter, admin_addr, 3, b"hash");

        threat_registry::validate_threat(oracle1, admin_addr, id);
        threat_registry::validate_threat(oracle1, admin_addr, id);
    }

    #[test(admin = @sigui, reporter = @0x999)]
    #[expected_failure(abort_code = ENOT_AUTHORIZED, location = sigui::threat_registry)]
    public fun test_unauthorized_oracle_rejected(admin: &signer, reporter: &signer) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);
        let id = threat_registry::report_threat(reporter, admin_addr, 3, b"hash");
        threat_registry::validate_threat(reporter, admin_addr, id);
    }

    #[test(admin = @sigui, oracle1 = @0x101, reporter = @0x999)]
    #[expected_failure(abort_code = ENOT_AUTHORIZED, location = sigui::threat_registry)]
    public fun test_unauthorized_add_oracle_rejected(admin: &signer, oracle1: &signer, reporter: &signer) {
        threat_registry::initialize(admin);
        threat_registry::add_oracle(reporter, signer::address_of(admin), signer::address_of(oracle1));
    }

    #[test(admin = @sigui, oracle1 = @0x101, oracle2 = @0x102, oracle3 = @0x103, reporter = @0x999)]
    #[expected_failure(abort_code = EALREADY_VALIDATED, location = sigui::threat_registry)]
    public fun test_already_validated_threat_rejected(
        admin: &signer,
        oracle1: &signer,
        oracle2: &signer,
        oracle3: &signer,
        reporter: &signer
    ) {
        timestamp::set_time_has_started_for_testing(&account::create_account_for_test(@0x1));
        threat_registry::initialize(admin);
        let admin_addr = signer::address_of(admin);
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle1));
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle2));
        threat_registry::add_oracle(admin, admin_addr, signer::address_of(oracle3));
        let id = threat_registry::report_threat(reporter, admin_addr, 3, b"hash");

        threat_registry::validate_threat(oracle1, admin_addr, id);
        threat_registry::validate_threat(oracle2, admin_addr, id);
        threat_registry::validate_threat(oracle3, admin_addr, id);
    }

    #[test(admin = @sigui)]
    #[expected_failure(abort_code = ETHREAT_NOT_FOUND, location = sigui::threat_registry)]
    public fun test_validate_unknown_threat_fails(admin: &signer) {
        threat_registry::initialize(admin);
        threat_registry::validate_threat(admin, signer::address_of(admin), 42);
    }

    #[test(admin = @sigui)]
    public fun test_unknown_threat_not_validated(admin: &signer) {
        threat_registry::initialize(admin);
        assert!(!threat_registry::is_threat_validated(signer::address_of(admin), 42), 1);
    }
}
