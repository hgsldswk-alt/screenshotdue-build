import Foundation

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30
    static let freeOpenLimit = 5
    static let freeHistoryDays = 30

    var firstOpen: Date
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro = false
    var purchaseUpdatedAt: Date?
    var trialDays: Int

    init(firstOpen: Date, proStartedAt: Date? = nil, trialClaimedAt: Date? = nil,
         purchasedPro: Bool = false, purchaseUpdatedAt: Date? = nil, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.proStartedAt = proStartedAt
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.purchaseUpdatedAt = purchaseUpdatedAt
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, purchaseUpdatedAt, trialDays
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try values.decode(Date.self, forKey: .firstOpen)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decodeIfPresent(Bool.self, forKey: .purchasedPro) ?? false
        purchaseUpdatedAt = try values.decodeIfPresent(Date.self, forKey: .purchaseUpdatedAt)
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date {
        let localStart = proStartedAt ?? firstOpen
        return min(localStart, trialClaimedAt ?? localStart)
    }

    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * 86_400) }

    func remainingDays(at now: Date) -> Int {
        guard trialDays > 0, now < trialEnd else { return 0 }
        let seconds = trialEnd.timeIntervalSince(max(now, trialStart))
        return Int(ceil(seconds / 86_400))
    }

    func hasPro(at now: Date, free: Bool = Launch.freePeriod) -> Bool {
        free || purchasedPro || (trialDays > 0 && now >= trialStart && now < trialEnd)
    }

    func canAdd(openCount: Int, at now: Date) -> Bool {
        hasPro(at: now) || openCount < Self.freeOpenLimit
    }

    mutating func reconcile(verifiedTrial: Date?, verifiedPurchase: Bool?, purchaseDate: Date? = nil) {
        if let verifiedTrial {
            trialClaimedAt = min(trialClaimedAt ?? verifiedTrial, verifiedTrial)
            if trialDays == 0 { trialDays = Self.legacyTrialDays }
        }
        if let verifiedPurchase, let purchaseDate {
            guard purchaseUpdatedAt.map({ purchaseDate >= $0 }) ?? true else { return }
            purchaseUpdatedAt = purchaseDate
            purchasedPro = verifiedPurchase
        } else if let verifiedPurchase {
            purchasedPro = verifiedPurchase
        }
    }
}
