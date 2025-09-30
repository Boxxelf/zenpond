//
//  ContentView.swift
//  ex5
//
//  Created by Tina on 9/25/25.
//


import SwiftUI
import AVFoundation
import UIKit
import Combine

struct ContentView: View {
    @State private var showOnboarding = false
    @State private var showPond = false
    @State private var ripples: [Ripple] = []
    @State private var koi: [Koi] = []
    @State private var foods: [Food] = []
    @State private var musicPlayer: AVAudioPlayer?
    @State private var sfxPlayers: [AVAudioPlayer] = []
    let frameTimer = Timer.publish(every: 1/60, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack { if showPond { pondView } else if showOnboarding { onboardingView } else { titleView } }
            .environment(\.font, .system(.body, design: .serif))
    }

    var titleView: some View {
        ZStack {
            waterBackground
            VStack(spacing: 18) {
                Text("Zen Pond").font(.system(size: 44, weight: .semibold, design: .serif))
                Text("Tap to place food • Ripples • Grow koi").font(.subheadline).foregroundStyle(.secondary)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showOnboarding = true
                } label: {
                    Text("Begin").font(.headline).padding(.horizontal, 28).padding(.vertical, 14).background(.ultraThinMaterial, in: Capsule())
                }
            }.padding()
        }
    }

    var onboardingView: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 20)
            Text("Welcome to Zen Pond").font(.title.bold())
            VStack(alignment: .leading, spacing: 12) {
                bullet("Tap anywhere to drop fish food")
                bullet("Koi gather and eat")
                bullet("Eating makes koi grow fast")
                bullet("Ambient music and subtle haptics")
            }.foregroundStyle(.secondary)
            Spacer()
            Button {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showOnboarding = false
                showPond = true
                setupAudioSession()
                playMusic(name: "bg_music", ext: "mp3")
            } label: {
                Text("Start").font(.headline).padding(.horizontal, 28).padding(.vertical, 14).background(.blue.opacity(0.2), in: Capsule())
            }.padding(.bottom, 30)
        }
        .padding()
        .background(LinearGradient(colors: [.white, .cyan.opacity(0.08)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(.primary.opacity(0.2)).frame(width: 6, height: 6)
            Text(text)
        }
    }

    var pondView: some View {
        GeometryReader { geo in
            ZStack {
                waterBackground

                ForEach(ripples) { r in
                    Circle()
                        .stroke(r.color, lineWidth: max(1, 6 * (1 - r.progress)))
                        .frame(width: r.maxRadius * r.progress * 2, height: r.maxRadius * r.progress * 2)
                        .position(r.center)
                        .opacity(1 - r.progress)
                        .blur(radius: 1 + 3 * r.progress)
                }

                ForEach(foods) { f in
                    ZStack {
                        Circle().fill(Color.brown.opacity(0.9)).frame(width: f.size, height: f.size)
                        Circle().stroke(.white.opacity(0.15), lineWidth: 1).frame(width: f.size + 3, height: f.size + 3)
                    }
                    .shadow(radius: 2, y: 1)
                    .position(f.position)
                }

                ForEach(koi) { k in KoiView(koi: k) }

                VStack {
                    HStack {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            stopMusic()
                            showPond = false
                        } label: {
                            Label("Menu", systemImage: "chevron.left")
                        }
                        Spacer()
                    }
                    .padding(12)
                    Spacer()
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onEnded { value in
                    addRipple(at: value.location)
                    dropFood(at: value.location)
                    playSFX(name: "water_tap", ext: "mp3")
                    if #available(iOS 13.0, *) { UIImpactFeedbackGenerator(style: .soft).impactOccurred() } else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                }
            )
            .onAppear { seedPond(in: geo.size) }
            .onReceive(frameTimer) { _ in tick(in: geo.size) }
        }
    }

    var waterBackground: some View {
        ZStack {
            AngularGradient(gradient: Gradient(colors: [.cyan.opacity(0.35), .blue.opacity(0.25), .teal.opacity(0.25)]), center: .center).ignoresSafeArea()
            RadialGradient(colors: [.white.opacity(0.08), .clear], center: .center, startRadius: 0, endRadius: 300).blendMode(.softLight)
        }
    }

    func tick(in size: CGSize) {
        ripples.removeAll { !$0.isAlive }
        sfxPlayers.removeAll { !$0.isPlaying }
        foods = foods.filter { Date().timeIntervalSince($0.spawn) < $0.lifetime }
        let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        var updatedFoods = foods
        koi = koi.map { k in
            var nk = k
            if let idx = nearestFoodIndex(from: nk.position, foods: updatedFoods) {
                let target = updatedFoods[idx]
                let angleToFood = atan2(target.position.y - nk.position.y, target.position.x - nk.position.x)
                let diff = shortestAngle(from: nk.heading, to: angleToFood)
                nk.heading += diff * 0.25
                let d = hypot(nk.position.x - target.position.x, nk.position.y - target.position.y)
                if d < max(24, target.size * 1.25) {
                    nk.length = min(nk.length + 1.2, nk.maxLength)
                    nk.lastFed = Date()
                    nk.scale = min(1.18, nk.scale + 0.06)
                    updatedFoods[idx].nutrition -= 1.6
                    updatedFoods[idx].size = max(6, updatedFoods[idx].size - 0.7)
                    if updatedFoods[idx].nutrition <= 0 { updatedFoods.remove(at: idx) }
                }
            } else {
                nk.heading += .random(in: -0.02...0.02)
            }
            nk.scale = max(1.0, nk.scale * 0.92)
            let spd = nk.speed * CGFloat.random(in: 0.96...1.04)
            nk.position.x += cos(nk.heading) * spd
            nk.position.y += sin(nk.heading) * spd
            if !bounds.insetBy(dx: 24, dy: 24).contains(nk.position) {
                let c = CGPoint(x: bounds.midX, y: bounds.midY)
                let ang = atan2(c.y - nk.position.y, c.x - nk.position.x)
                nk.heading = ang + .random(in: -0.2...0.2)
                nk.position.x = max(24, min(size.width - 24, nk.position.x))
                nk.position.y = max(24, min(size.height - 24, nk.position.y))
            }
            return nk
        }
        foods = updatedFoods
    }

    func nearestFoodIndex(from p: CGPoint, foods: [Food]) -> Int? {
        guard !foods.isEmpty else { return nil }
        var minIdx = 0
        var minDist = CGFloat.greatestFiniteMagnitude
        for i in foods.indices {
            let f = foods[i]
            let d = hypot(f.position.x - p.x, f.position.y - p.y)
            if d < minDist { minDist = d; minIdx = i }
        }
        return minIdx
    }

    func shortestAngle(from a: CGFloat, to b: CGFloat) -> CGFloat {
        var d = b - a
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        return d
    }

    func dropFood(at point: CGPoint) {
        let pellet = Food(position: point, spawn: Date(), lifetime: 6.0, size: 12, nutrition: 14)
        foods.append(pellet)
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.06) {
                addRipple(at: CGPoint(x: point.x + .random(in: -8...8), y: point.y + .random(in: -8...8)))
            }
        }
    }

    func seedPond(in size: CGSize) {
        koi = (0..<7).map { _ in
            Koi(
                position: CGPoint(x: .random(in: 60...(size.width - 60)), y: .random(in: 160...(size.height - 80))),
                heading: .random(in: -CGFloat.pi...CGFloat.pi),
                length: .random(in: 62...84),
                baseColor: [.orange, .red, .yellow, .white].randomElement()!,
                accent: [.white, .black.opacity(0.75)].randomElement()!,
                speed: .random(in: 0.65...1.1),
                maxLength: 140,
                scale: 1.0
            )
        }
    }

    func addRipple(at p: CGPoint) { ripples.append(Ripple(center: p)) }

    func setupAudioSession() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try s.setActive(true)
        } catch { print("Audio session error:", error) }
    }

    func playMusic(name: String, ext: String = "mp3") {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        do {
            musicPlayer = try AVAudioPlayer(contentsOf: url)
            musicPlayer?.numberOfLoops = -1
            musicPlayer?.volume = 0.4
            musicPlayer?.prepareToPlay()
            musicPlayer?.play()
        } catch { print("Music error:", error) }
    }

    func stopMusic() { musicPlayer?.stop(); musicPlayer = nil }

    func playSFX(name: String, ext: String = "mp3", volume: Float = 0.9) {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = volume
            p.play()
            sfxPlayers.append(p)
        } catch { print("SFX error:", error) }
    }
}

struct Ripple: Identifiable {
    let id = UUID()
    var center: CGPoint
    var startDate: Date = Date()
    var duration: TimeInterval = 0.9
    var maxRadius: CGFloat = 150
    var color: Color = Color.cyan.opacity(0.35)
    var progress: CGFloat { CGFloat(max(0, min(1, Date().timeIntervalSince(startDate) / duration))) }
    var isAlive: Bool { Date().timeIntervalSince(startDate) < duration }
}

struct Food: Identifiable {
    let id = UUID()
    var position: CGPoint
    var spawn: Date
    var lifetime: TimeInterval
    var size: CGFloat
    var nutrition: CGFloat
}

struct Koi: Identifiable {
    let id = UUID()
    var position: CGPoint
    var heading: CGFloat
    var length: CGFloat
    var baseColor: Color
    var accent: Color
    var speed: CGFloat
    var maxLength: CGFloat
    var lastFed: Date? = nil
    var scale: CGFloat
}

struct KoiView: View, Identifiable {
    let id = UUID()
    var koi: Koi
    var body: some View {
        let w = koi.length
        let h = koi.length * 0.32
        let tailW = w * 0.26
        let finW = w * 0.22
        let finH = h * 0.45
        ZStack {
            KoiTail().fill(koi.baseColor.opacity(0.95)).frame(width: tailW, height: h * 0.9).offset(x: -w * 0.38)
            Ellipse().fill(koi.baseColor.gradient).frame(width: w, height: h).overlay(Ellipse().stroke(.white.opacity(0.2), lineWidth: 1))
            Ellipse().fill(koi.baseColor.opacity(0.75)).frame(width: finW * 0.7, height: finH * 0.75).offset(y: -h * 0.55)
            Ellipse().fill(koi.baseColor.opacity(0.85)).frame(width: finW, height: finH).rotationEffect(.degrees(-35)).offset(x: -w * 0.12, y: h * 0.25)
            Ellipse().fill(koi.baseColor.opacity(0.85)).frame(width: finW, height: finH).rotationEffect(.degrees(35)).offset(x: -w * 0.12, y: -h * 0.25)
            Ellipse().fill(.white.opacity(0.18)).frame(width: w * 0.36, height: h * 0.28).offset(x: w * 0.15, y: -h * 0.08).blur(radius: 2)
            Circle().fill(koi.accent).frame(width: h * 0.22, height: h * 0.22).offset(x: w * 0.28, y: -h * 0.08)
                .overlay(Circle().fill(.white.opacity(0.6)).frame(width: h * 0.09, height: h * 0.09).offset(x: h * 0.04, y: -h * 0.03))
        }
        .scaleEffect(koi.scale)
        .rotationEffect(.radians(koi.heading))
        .position(koi.position)
        .shadow(radius: 3, y: 1)
        .animation(.easeOut(duration: 0.15), value: koi.scale)
    }
}

struct KoiTail: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        p.move(to: CGPoint(x: rect.minX, y: midY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.35))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX + rect.width * 0.4, y: midY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: midY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.35))
        p.closeSubpath()
        return p
    }
}


#Preview {
    ContentView()
}
