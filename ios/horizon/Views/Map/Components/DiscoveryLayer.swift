//
//  DiscoveryLayer.swift
//  horizon
//
//  Direct GPU SDF Fog view powered by Discovery.metal. Zero FogMask Canvas
//  redraws, zero 2-pass Gaussian blur, seamless 4-octave UV phase continuity
//  across rolling world re-anchors, and full Reduce Motion / thermal throttling.
//

import SwiftUI
import simd

struct DiscoveryLayer: View {
    let camera: MapCameraModel
    let onRevealComplete: () -> Void

    @State private var shaderReady = false
    @State private var thermalState = ProcessInfo.processInfo.thermalState
    @State private var windStart = ContinuousClock.now
    @State private var pausedAt: ContinuousClock.Instant?
    @State private var revealStart: ContinuousClock.Instant?

    var body: some View {
        let projection = camera.projection
        let fogOpacity = camera.fogOpacity
        let revealArea = camera.activeRevealArea
        let moving = camera.animateFog && thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
        let isRevealing = revealArea != nil

        // Wind runs at 30 Hz (15 Hz in Low Power Mode); reveals run smoothly at 30 Hz.
        let interval = (!isRevealing && ProcessInfo.processInfo.isLowPowerModeEnabled) ? 1.0 / 15 : 1.0 / 30
        let paused = !shaderReady || fogOpacity <= 0.001 || (!moving && !isRevealing)

        TimelineView(.animation(minimumInterval: interval, paused: paused)) { _ in
            let now = ContinuousClock.now
            let time = windStart.duration(to: pausedAt ?? now) / .seconds(1) * 2.4
            let progress: Double = {
                guard isRevealing, let revealStart else { return 0 }
                return min(1.0, revealStart.duration(to: now) / .seconds(1.2))
            }()

            if fogOpacity > 0.001 && shaderReady {
                Rectangle()
                    .fill(.white)
                    .colorEffect(
                        Self.cloudShader(
                            projection: projection,
                            time: time,
                            phases: camera.cloudPhases,
                            revealArea: revealArea,
                            progress: progress,
                            pocketFloats: camera.gpuPocketFloats
                        )
                    )
                    .onChange(of: progress >= 1.0, initial: true) { _, done in
                        if done && isRevealing {
                            onRevealComplete()
                        }
                    }
            } else if fogOpacity > 0.001 {
                Color("CloudShadow").opacity(0.8)
            }
        }
        .onChange(of: camera.revealNonce, initial: true) { _, _ in
            if camera.activeRevealArea != nil {
                revealStart = .now
                if !shaderReady || fogOpacity <= 0.001 {
                    onRevealComplete()
                }
            } else {
                revealStart = nil
            }
        }
        .onChange(of: fogOpacity <= 0.001) { _, hidden in
            if hidden && camera.activeRevealArea != nil {
                onRevealComplete()
            }
        }
        .onChange(of: moving, initial: true) { _, isMoving in
            if !isMoving {
                pausedAt = .now
            } else if let pausedAt {
                windStart += pausedAt.duration(to: .now)
                self.pausedAt = nil
            }
        }
        .task {
            do {
                let warmup = Self.cloudShader(
                    projection: GroundProjection(),
                    time: 0,
                    phases: CloudUVPhases(),
                    revealArea: nil,
                    progress: 0,
                    pocketFloats: []
                )
                try await warmup.compile(as: .colorEffect)
                shaderReady = true
            } catch {
                return
            }
            thermalState = ProcessInfo.processInfo.thermalState
            for await _ in NotificationCenter.default.notifications(named: ProcessInfo.thermalStateDidChangeNotification) {
                thermalState = ProcessInfo.processInfo.thermalState
            }
        }
    }

    private static func cloudShader(
        projection: GroundProjection,
        time: Double,
        phases: CloudUVPhases,
        revealArea: DiscoveryArea?,
        progress: Double,
        pocketFloats: [Float]
    ) -> Shader {
        let rCenter = revealArea?.center ?? .zero
        let rRadius = Float(revealArea?.radius ?? 0)
        let rSeed = Float(revealArea?.seed ?? 0)
        let safePockets: [Float] = pocketFloats.isEmpty ? [0, 0, 0, 0] : pocketFloats
        return ShaderLibrary.cloudCover(
            .image(Image("FogDensity")),
            .float2(projection.screen),
            .float2(projection.meters),
            .float2(projection.metersPerPoint),
            .float(projection.perspective),
            .float(time),
            .color(Color("CloudShadow")),
            .color(Color("CloudHighlight")),
            .float4(phases.phaseA.x, phases.phaseA.y, phases.phaseA.z, phases.phaseA.w),
            .float4(phases.phaseB.x, phases.phaseB.y, phases.phaseB.z, phases.phaseB.w),
            .float2(rCenter),
            .float(rRadius),
            .float(rSeed),
            .float(progress),
            .color(Color("AppPrimary")),
            .floatArray(safePockets)
        )
    }
}
