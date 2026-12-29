type Failure = (i32, i32, i32);

pub(super) fn expired(failure: Failure, minute: i32, index: usize) -> bool {
    index == 0 && minute.saturating_sub(failure.0) >= 15
}

pub(super) fn expire_if_needed(failure: Failure, minute: i32, index: usize) -> Failure {
    if expired(failure, minute, index) {
        (0, 0, 0)
    } else {
        failure
    }
}

pub(super) fn blocked(failure: Failure, minute: i32) -> bool {
    // Buckets use wall-clock minutes. Two buckets ensure at least one full minute elapses.
    let cooldown = match failure.2 {
        31.. => 15,
        15.. => 5,
        7.. => 2,
        _ => 0,
    };
    cooldown != 0 && minute.saturating_sub(failure.0) < cooldown
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn password_attempts_expire_after_each_cooldown() {
        assert!(!blocked((100, 6, 6), 100));
        for (attempts, cooldown) in [(7, 2), (15, 5), (31, 15)] {
            assert!(blocked((100, 1, attempts), 100 + cooldown - 1));
            assert!(!blocked((100, 1, attempts), 100 + cooldown));
        }
    }

    #[test]
    fn inactivity_expires_only_password_failure_history() {
        let history = (100, 1, 31);
        assert_eq!(expire_if_needed(history, 114, 0), history);
        assert_eq!(expire_if_needed(history, 115, 0), (0, 0, 0));
        assert_eq!(expire_if_needed(history, 115, 1), history);
    }
}
