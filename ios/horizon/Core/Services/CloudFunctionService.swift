//
//  CloudFunctionService.swift
//  horizon
//
//  Clean-slate Firebase Callable client for Horizon's single unified
//  `generateQuests` endpoint (modes: planArchetypes | area | spot | liveDrop).
//  Mirrors functions/docs/api-contracts.md.
//

import CoreLocation
import FirebaseAuth
import FirebaseFunctions
import Foundation

// MARK: - Shared Wire Payloads

nonisolated struct PreferencesPayload: Encodable, Sendable {
    let interests: [String]
    let budget: [BudgetLevel]
    let transportation: [TransportationMode]
    let additionalContext: String?

    @MainActor
    init(_ profile: UserProfile) {
        self.interests = profile.interests
        self.budget = profile.budget
        self.transportation = profile.transportation
        self.additionalContext = profile.additionalContext
    }
}

nonisolated struct BoldnessPayload: Encodable, Sendable {
    let baseline: Int
    let effective: Double

    init(_ state: BoldnessState) {
        self.baseline = state.baseline
        self.effective = state.effective
    }
}

nonisolated struct LocalContextPayload: Encodable, Sendable {
    let localHour: Int
    let dayOfWeek: Int

    static func now() -> LocalContextPayload {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: .now)
        let weekday = cal.component(.weekday, from: .now)
        return LocalContextPayload(localHour: hour, dayOfWeek: weekday)
    }
}

nonisolated struct CandidateWirePayload: Encodable, Sendable {
    let pid: String
    let name: String
    let category: String
    let distanceMeters: Double
    let isExploredArea: Bool
    let isIconicCandidate: Bool
    let densityTier: DensityTier
    let localDensityRadiusMeters: Double
    let domain: String?

    init(_ candidate: DiscoveredCandidate) {
        self.pid = candidate.pid
        self.name = candidate.name
        self.category = candidate.category
        self.distanceMeters = candidate.distanceMeters
        self.isExploredArea = candidate.isExploredArea
        self.isIconicCandidate = candidate.isIconicCandidate
        self.densityTier = candidate.densityTier
        self.localDensityRadiusMeters = candidate.localDensityRadiusMeters
        self.domain = candidate.domain
    }
}

// MARK: - Mode Requests

private nonisolated struct PlanArchetypesRequest: Encodable, Sendable {
    let mode = "planArchetypes"
    let preferences: PreferencesPayload
    let boldness: BoldnessPayload
    let localContext: LocalContextPayload
    let count: Int
    let recentArchetypes: [String]?
}

private nonisolated struct AreaQuestsRequest: Encodable, Sendable {
    let mode = "area"
    let areaName: String?
    let preferences: PreferencesPayload
    let boldness: BoldnessPayload
    let localContext: LocalContextPayload
    let tasteSummary: LocalTasteSummary?
    let candidates: [CandidateWirePayload]
}

private nonisolated struct SpotQuestsRequest: Encodable, Sendable {
    let mode = "spot"
    let expandedFromTapMeters: Double?
    let preferences: PreferencesPayload
    let boldness: BoldnessPayload
    let localContext: LocalContextPayload
    let tasteSummary: LocalTasteSummary?
    let candidates: [CandidateWirePayload]
}

private nonisolated struct LiveDropRequest: Encodable, Sendable {
    let mode = "liveDrop"
    let latitude: Double
    let longitude: Double
    let preferences: PreferencesPayload
    let boldness: BoldnessPayload
    let localContext: LocalContextPayload
    let tasteSummary: LocalTasteSummary?
    let candidates: [CandidateWirePayload]
}

// MARK: - Responses

private nonisolated struct PlanArchetypesResponse: Decodable, Sendable {
    let archetypes: [ArchetypeQuery]
}

nonisolated struct GeneratedSidequestPayload: Decodable, Sendable {
    let pid: String
    let title: String
    let actionDescription: String
    let whyHere: String
    let boldnessTier: BoldnessTier
    let boldnessScore: Double
    let discoveryKind: DiscoveryKind
    let unlockScale: UnlockScale
    let unlockRadiusMeters: Double
    let estimatedActivityMinutes: Int
    let categories: [String]
    let liveReason: String?
    let ttlHours: Int?
    let expiresAtMs: Double?
}

nonisolated struct GenerateQuestsResponse: Decodable, Sendable {
    let sidequests: [GeneratedSidequestPayload]
    let weatherBucket: String?
}

// MARK: - Errors

enum CloudFunctionError: LocalizedError {
    case offline
    case unauthenticated
    case invalidArgument(String)
    case serverError(String)
    case malformedResponse
    case rateLimited(retryAt: Date?)
    case temporarilyUnavailable(message: String, retryAt: Date?)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .offline:
            return "You're offline. Connect to the internet to find new Sidequests."
        case .unauthenticated:
            return "Couldn't verify your session. Check your connection and try again."
        case .invalidArgument(let message):
            return message.isEmpty ? "The request couldn't be processed." : message
        case .serverError(let message):
            let raw = message.trimmingCharacters(in: .whitespacesAndNewlines)
            let isRawCode = raw.isEmpty || raw == raw.uppercased()
            return isRawCode ? "Couldn't load Sidequests right now. Please try again in a moment." : raw
        case .malformedResponse:
            return "Received an unexpected response. Please try again."
        case .rateLimited:
            return "You've explored a lot today! Check back tomorrow for fresh Sidequests."
        case .temporarilyUnavailable(let message, _):
            let raw = message.trimmingCharacters(in: .whitespacesAndNewlines)
            let isRawCode = raw.isEmpty || raw == raw.uppercased()
            return isRawCode ? "Sidequests are temporarily busy. Try again in a moment." : raw
        case .timedOut:
            return "That took a bit too long. Please try again."
        }
    }
}

// MARK: - Service

final class CloudFunctionService {
    private let functions = Functions.functions()

    /// Live Mini-Scout: generates fresh 1–3 word MapKit-safe place archetypes.
    func planArchetypes(
        profile: UserProfile,
        boldness: BoldnessState,
        count: Int = 4,
        recentArchetypes: [String]? = nil
    ) async throws -> [ArchetypeQuery] {
        let request = PlanArchetypesRequest(
            preferences: PreferencesPayload(profile),
            boldness: BoldnessPayload(boldness),
            localContext: .now(),
            count: count,
            recentArchetypes: recentArchetypes
        )
        let response: PlanArchetypesResponse = try await call("generateQuests", with: request)
        return response.archetypes
    }

    /// Area curation: picks & writes up to 6 Sidequests (~2 Must-See + ~4 Personal).
    func generateAreaSidequests(
        areaName: String?,
        profile: UserProfile,
        boldness: BoldnessState,
        tasteSummary: LocalTasteSummary?,
        candidates: [DiscoveredCandidate]
    ) async throws -> [GeneratedSidequestPayload] {
        let request = AreaQuestsRequest(
            areaName: areaName,
            preferences: PreferencesPayload(profile),
            boldness: BoldnessPayload(boldness),
            localContext: .now(),
            tasteSummary: tasteSummary,
            candidates: candidates.prefix(ValidationLimits.maxAreaCandidates).map(CandidateWirePayload.init)
        )
        let response: GenerateQuestsResponse = try await call("generateQuests", with: request)
        return response.sidequests
    }

    /// Tap-in-fog curation: picks & writes 1–2 Sidequests right at the tapped spot.
    func generateSpotSidequests(
        expandedFromTapMeters: Double?,
        profile: UserProfile,
        boldness: BoldnessState,
        tasteSummary: LocalTasteSummary?,
        candidates: [DiscoveredCandidate]
    ) async throws -> [GeneratedSidequestPayload] {
        let request = SpotQuestsRequest(
            expandedFromTapMeters: expandedFromTapMeters,
            preferences: PreferencesPayload(profile),
            boldness: BoldnessPayload(boldness),
            localContext: .now(),
            tasteSummary: tasteSummary,
            candidates: candidates.prefix(ValidationLimits.maxSpotCandidates).map(CandidateWirePayload.init)
        )
        let response: GenerateQuestsResponse = try await call("generateQuests", with: request)
        return response.sidequests
    }

    /// Daily timed Live Drop (3h–24h expiry, weather & time-of-day aware).
    func generateLiveDrops(
        coordinate: CLLocationCoordinate2D,
        profile: UserProfile,
        boldness: BoldnessState,
        tasteSummary: LocalTasteSummary?,
        candidates: [DiscoveredCandidate]
    ) async throws -> GenerateQuestsResponse {
        let request = LiveDropRequest(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            preferences: PreferencesPayload(profile),
            boldness: BoldnessPayload(boldness),
            localContext: .now(),
            tasteSummary: tasteSummary,
            candidates: candidates.prefix(ValidationLimits.maxSpotCandidates).map(CandidateWirePayload.init)
        )
        return try await call("generateQuests", with: request)
    }

    // MARK: Transport

    private func call<Request: Encodable & Sendable, Response: Decodable & Sendable>(
        _ name: String,
        with request: Request
    ) async throws -> Response {
        do {
            try await AnonymousSession.shared.ensure()
        } catch {
            throw Self.mapped(error)
        }

        var callable: Callable<Request, Response> = functions.httpsCallable(name)
        callable.timeoutInterval = 55
        do {
            return try await callable.call(request)
        } catch is DecodingError {
            throw CloudFunctionError.malformedResponse
        } catch {
            throw Self.mapped(error)
        }
    }

    private static func mapped(_ error: Error) -> CloudFunctionError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return nsError.code == NSURLErrorTimedOut ? .timedOut : .offline
        }
        if nsError.domain == AuthErrorDomain,
           AuthErrorCode(rawValue: nsError.code) == .networkError {
            return .offline
        }
        if nsError.domain == FunctionsErrorDomain {
            let message = nsError.localizedDescription
            switch FunctionsErrorCode(rawValue: nsError.code) {
            case .unauthenticated, .permissionDenied: return .unauthenticated
            case .invalidArgument: return .invalidArgument(message)
            case .resourceExhausted: return .rateLimited(retryAt: retryAt(from: nsError))
            case .unavailable, .failedPrecondition:
                return .temporarilyUnavailable(message: message, retryAt: retryAt(from: nsError))
            case .deadlineExceeded: return .timedOut
            default: return .serverError(message)
            }
        }
        return .serverError(error.localizedDescription)
    }

    private static func retryAt(from error: NSError) -> Date? {
        guard
            let details = error.userInfo[FunctionsErrorDetailsKey] as? [String: Any],
            let iso = details["retryAt"] as? String
        else { return nil }
        return ISO8601DateFormatter().date(from: iso)
    }
}
