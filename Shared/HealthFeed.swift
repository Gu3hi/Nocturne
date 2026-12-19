import HealthKit
import Foundation

@MainActor
final class HealthFeed {
    static let heart = HKQuantityType(.heartRate)
    static let sleep = HKCategoryType(.sleepAnalysis)
    static let types: Set<HKSampleType> = [heart,sleep]
    private let store = HKHealthStore()
    private var observers: [HKObserverQuery] = []
    private var generation = 0
    private var snapshot = Snapshot()
    private var baselineRead = false
    private var receiver: ((Snapshot) -> Void)?
    private var revision = 0
    private var delivered = 0

    func ask() async throws {
        try await store.requestAuthorization(toShare: [], read: Set(Self.types))
    }

    func listen(_ receive: @escaping (Snapshot) -> Void) {
        guard observers.isEmpty, HKHealthStore.isHealthDataAvailable() else { return }
        receiver = receive
        let token = generation
        for type in Self.types {
            let observer = HKObserverQuery(sampleType:type, predicate:nil) { [weak self] _, done, error in
                Task { @MainActor in
                    defer { done() }
                    guard let self, token == self.generation else { return }
                    await self.refresh()
                }
            }
            observers.append(observer)
            store.execute(observer)
            #if os(watchOS)
            store.enableBackgroundDelivery(for:type,frequency:.immediate) { _,_ in }
            #endif
        }
        Task { await refresh() }
    }

    func stop() {
        generation += 1
        for query in observers { store.stop(query) }
        observers.removeAll()
        #if os(watchOS)
        for type in Self.types { store.disableBackgroundDelivery(for:type) { _,_ in } }
        #endif
        snapshot = Snapshot()
        baselineRead = false
        receiver = nil
    }

    func refresh() async {
        guard receiver != nil else { return }
        let token = generation
        revision += 1
        let seq = revision
        let now = Date(), initial = !baselineRead
        let from = now.addingTimeInterval(initial ? -36*3600 : -900)
        let hr = await samples(Self.heart, since:from, until:now)
        guard token == generation else { return }
        let sleep = await samples(Self.sleep, since:from, until:now)
        guard token == generation, seq > delivered else { return }
        delivered = seq
        let history = Self.decode(hr, sleep, from:from, until:now)
        let pulses = history.pulses, segments = history.segments
        if initial && hr != nil && sleep != nil {
            snapshot.baseline = Snapshot.sleepMedian(pulses:pulses,segments:segments,now:now)
            baselineRead = true
        }
        if hr != nil { snapshot.pulses = Array(pulses.filter { now.timeIntervalSince($0.at) <= 900 }.prefix(40)) }
        if sleep != nil { snapshot.sleep = segments.first { now.timeIntervalSince($0.to) <= 600 } }
        snapshot.unavailable = hr == nil || sleep == nil
        receiver?(snapshot)
    }

    struct History {
        var pulses: [Pulse] = []
        var segments: [Segment] = []
        var unavailable = false
    }

    func history(from: Date, until: Date) async -> History {
        let hr = await samples(Self.heart, since:from, until:until, overlap:true)
        if Task.isCancelled { return History() }
        let sleep = await samples(Self.sleep, since:from, until:until, overlap:true)
        return Self.decode(hr,sleep,from:from,until:until)
    }

    private static func decode(_ hr: [HKSample]?, _ sleep: [HKSample]?, from: Date, until now: Date) -> History {
        let unit = HKUnit.count().unitDivided(by:.minute())
        let pulses = (hr as? [HKQuantitySample] ?? []).map {
            Pulse(at:$0.endDate,bpm:$0.quantity.doubleValue(for:unit))
        }.filter { (25...220).contains($0.bpm) && $0.at >= from && $0.at <= now }
        let segments = (sleep as? [HKCategorySample] ?? []).compactMap { sample -> Segment? in
            let mark: SleepMark
            switch HKCategoryValueSleepAnalysis(rawValue:sample.value) {
            case .asleepDeep: mark = .deep
            case .asleepCore: mark = .core
            case .asleepREM: mark = .rem
            case .asleepUnspecified: mark = .asleep
            case .awake: mark = .awake
            default: return nil
            }
            return Segment(from:max(from,sample.startDate),to:min(now,sample.endDate),mark:mark)
        }.filter { $0.to >= $0.from }
        return History(pulses:pulses,segments:segments,unavailable:hr == nil || sleep == nil)
    }

    private func samples(_ type: HKSampleType, since: Date, until: Date, overlap: Bool = false) async -> [HKSample]? {
        let interval = HKQuery.predicateForSamples(withStart:since,end:until,options:overlap ? [] : .strictEndDate)
        let manual = HKQuery.predicateForObjects(withMetadataKey:HKMetadataKeyWasUserEntered,
                                                operatorType:.equalTo,value:true)
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates:[
            interval,NSCompoundPredicate(notPredicateWithSubpredicate:manual)
        ])
        let order = NSSortDescriptor(key:HKSampleSortIdentifierEndDate,ascending:false)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType:type,predicate:predicate,limit:overlap ? HKObjectQueryNoLimit : 5000,sortDescriptors:[order]) {
                _, records, error in
                continuation.resume(returning:error == nil ? records : nil)
            }
            store.execute(query)
        }
    }
}
