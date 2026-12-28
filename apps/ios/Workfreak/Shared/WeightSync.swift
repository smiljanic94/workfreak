import Foundation

/// Jedna kilaža u celoj aplikaciji: važi najnovije merenje, bilo da je sa vage (Apple Health) ili uneto u aplikaciji.
enum WeightSync {
    static let weightKey = "profile.weight"
    static let dateKey = "profile.weightSetAt"
    /// Vrednost koju je upravo upisalo usklađivanje sa Health-om; Nalog je po tome razlikuje od korisnikovog unosa.
    @MainActor static var adopted: Double?

    /// Korisnik je sam uneo težinu: od ovog trenutka važi njegov unos, dok Health ne dobije novije merenje.
    static func markManual() {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: dateKey)
    }

    /// Težina koja se prikazuje: merenje iz Health-a ako je novije od unosa u aplikaciji, inače unos.
    static func current(profile: Double, setAt: Double, health: Double?, measuredAt: Date?) -> Double {
        if let health, let measuredAt, measuredAt.timeIntervalSince1970 >= setAt {
            return health
        }
        return profile
    }

    /// Ista težina, pročitana iz sačuvanih vrednosti; za mesta koja nisu ekran.
    static func current(health: Double?, measuredAt: Date?) -> Double {
        let defaults = UserDefaults.standard
        let profile = defaults.object(forKey: weightKey) as? Double ?? Plan.Defaults.weight
        return current(profile: profile, setAt: defaults.double(forKey: dateKey), health: health, measuredAt: measuredAt)
    }

    /// Ako je merenje iz Health-a novije od unosa u aplikaciji, preuzima ga i profil, pa Nalog i početna pokazuju isto.
    /// Plan (kalorije i proteini) se pri tome ne preračunava, osim kad se cilj dostigne (`Plan.follow`).
    @MainActor
    static func adopt(health: Double?, measuredAt: Date?) {
        guard let health, let measuredAt else { return }
        let defaults = UserDefaults.standard
        guard measuredAt.timeIntervalSince1970 > defaults.double(forKey: dateKey) else { return }
        let rounded = (health * 10).rounded() / 10
        guard rounded >= 40, rounded <= 220 else { return }
        if rounded != defaults.object(forKey: weightKey) as? Double {
            adopted = rounded
        }
        defaults.set(rounded, forKey: weightKey)
        defaults.set(measuredAt.timeIntervalSince1970, forKey: dateKey)
        // Kalorije ostaju iste, ali početna težina plana mora da prati ispravku.
        if PlanProgress.began != nil {
            PlanProgress.markStart()
            Plan.follow()
        }
    }
}
