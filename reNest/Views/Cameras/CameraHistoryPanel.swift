//
//  CameraHistoryPanel.swift
//  reNest
//
//  The part of the old camera screen under the picture: "Today, 3 events", a filter and a
//  list / timeline switch, the events with thumbnails, and the GO LIVE bar at the bottom.
//  The events are pretend (demo home only); real cameras don't have history here yet.
//

import SwiftUI

struct CameraHistoryPanel: View {
    enum Kind: String, CaseIterable { case motion = "Motion", sound = "Sound", person = "People", clip = "Clips", doorbell = "Doorbell" }
    enum Span: String, CaseIterable { case day = "24 HOURS", week = "7 DAYS", sixty = "60 DAYS" }

    struct Event: Identifiable {
        let id: String
        let title: String
        let time: String
        let length: String
        let night: Bool
        let day: String
        let kind: Kind
    }

    /// The event being replayed, or nil while watching live. Shared with the picture above.
    @Binding var playing: String?
    var isDoorbell = false
    @State private var seeded = false

    @State private var events: [Event] = [
        Event(id: "a", title: "Dog bark", time: "9:48:07 AM", length: "10s", night: false, day: "Today", kind: .sound),
        Event(id: "b", title: "Motion • Zone 1", time: "8:05:03 AM", length: "12s", night: false, day: "Today", kind: .motion),
        Event(id: "c", title: "Motion • Zone 1", time: "6:55:31 AM", length: "5s", night: true, day: "Today", kind: .motion),
        Event(id: "d", title: "Motion • Zone 1", time: "10:22:38 PM", length: "53s", night: true, day: "Yesterday", kind: .motion),
        Event(id: "e", title: "Person seen", time: "7:41:12 PM", length: "21s", night: true, day: "Yesterday", kind: .person),
    ]
    @State private var timeline = false
    @State private var filter: Kind?
    @State private var range: Span = .week
    private let panel = Color(hex: 0x414450)

    private var visible: [Event] {
        events.filter { (filter == nil || $0.kind == filter) && (range != .day || $0.day == "Today") }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                if visible.isEmpty {
                    Text("No events").font(.nest(16)).foregroundStyle(.white.opacity(0.5)).padding(.top, 40)
                } else if timeline { timelineBody } else { listBody }
            }
            bottomBar
        }
        .background(panel)
        .foregroundStyle(.white)
        .onAppear {
            guard isDoorbell, !seeded else { return }
            seeded = true
            events.insert(Event(id: "r1", title: "Doorbell ring", time: "9:12:44 AM", length: "8s", night: false, day: "Today", kind: .doorbell), at: 0)
            events.insert(Event(id: "r2", title: "Doorbell ring", time: "6:30:05 PM", length: "11s", night: true, day: "Yesterday", kind: .doorbell), at: 4)
        }
    }

    private var todayCount: Int { visible.filter { $0.day == "Today" }.count }

    private var header: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.nest(21))
                Text("\(todayCount) event\(todayCount == 1 ? "" : "s")" + (filter.map { " · \($0.rawValue)" } ?? ""))
                    .font(.nest(14)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Menu {
                Button("All events") { filter = nil }
                ForEach(Kind.allCases, id: \.self) { kind in
                    Button(kind.rawValue) { filter = kind }
                }
            } label: {
                Image("cam-filter").resizable().scaledToFit().frame(width: 24, height: 24)
                    .opacity(filter == nil ? 1 : 0.6)
            }
            .accessibilityLabel("Filter")
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { timeline.toggle() }
            } label: {
                Image(timeline ? "cam-events" : "cam-timeline")
                    .resizable().scaledToFit().frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(timeline ? "Show list" : "Show timeline")
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
    }

    // MARK: List

    private var listBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["Today", "Yesterday"], id: \.self) { day in
                if day == "Yesterday", visible.contains(where: { $0.day == day }) {
                    Text(day).font(.nest(19)).padding(.horizontal, 14).padding(.vertical, 18)
                }
                ForEach(visible.filter { $0.day == day }) { event in
                    Button { play(event) } label: {
                    HStack(spacing: 14) {
                        EventThumb(night: event.night)
                            .frame(width: 196, height: 100)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title).font(.nest(19))
                            Text(event.time).font(.nest(14)).foregroundStyle(.white.opacity(0.4))
                            Text(event.length).font(.nest(14)).foregroundStyle(.white.opacity(0.4))
                        }
                        Spacer(minLength: 0)
                        if playing == event.title + " · " + event.time {
                            Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Color(hex: 0x8A87D9))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: Timeline

    private var timelineBody: some View {
        VStack(spacing: 0) {
            ForEach(visible.filter { $0.day == "Today" }) { event in
                Button { play(event) } label: {
                HStack(alignment: .top, spacing: 0) {
                    Text(event.time)
                        .font(.nest(13))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 96, alignment: .leading)
                    ZStack(alignment: .top) {
                        Rectangle().fill(.black.opacity(0.18)).frame(width: 36)
                        Circle().fill(Color(hex: 0x8A87D9)).frame(width: 11, height: 11).padding(.top, 12)
                    }
                    .frame(width: 36)
                    Spacer(minLength: 0)
                    EventThumb(night: event.night)
                        .frame(width: 118, height: 66)
                        .padding(.trailing, 14)
                }
                .frame(height: 120, alignment: .top)
                .padding(.leading, 14)
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }

    // MARK: Bottom bar

    private func play(_ event: Event) {
        playing = event.title + " · " + event.time
    }

    private func ring() {
        let now = Date.now.formatted(date: .omitted, time: .standard)
        events.insert(Event(id: UUID().uuidString, title: "Doorbell ring", time: now, length: "6s", night: false, day: "Today", kind: .doorbell), at: 0)
        filter = nil
        playing = "Doorbell ring · " + now
    }

    private func newClip() {
        let now = Date.now.formatted(date: .omitted, time: .standard)
        events.insert(Event(id: UUID().uuidString, title: "Clip", time: now, length: "15s", night: false, day: "Today", kind: .clip), at: 0)
        filter = nil
        playing = "Clip · " + now
    }

    private var bottomBar: some View {
        HStack {
            Menu {
                ForEach(Span.allCases, id: \.self) { item in
                    Button(item.rawValue.capitalized) { range = item }
                }
            } label: {
                barItem(range.rawValue) { Image("cam-days").resizable().scaledToFit() }
            }
            Button { playing = nil } label: {
                barItem("GO LIVE") { Image("cam-golive").resizable().scaledToFit() }
                    .opacity(playing == nil ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .disabled(playing == nil)
            if isDoorbell {
                Button { ring() } label: {
                    barItem("RING") { Image(systemName: "bell.fill").resizable().scaledToFit() }
                }
                .buttonStyle(.plain)
            }
            Button { newClip() } label: {
                barItem("NEW CLIP") { Image(systemName: "film").resizable().scaledToFit() }
            }
            .buttonStyle(.plain)
        }
        .frame(height: 68)
        .background(panel)
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.2)).frame(height: 1) }
    }

    private func barItem<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 6) {
            icon().frame(width: 24, height: 24)
            Text(title).font(.nest(11, .medium))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A small made-up frame from the porch camera, by day or by night.
private struct EventThumb: View {
    let night: Bool

    var body: some View {
        Canvas { gc, size in
            let w = size.width, h = size.height
            let sky = night ? [Color(hex: 0x0B1220), Color(hex: 0x1E2633)] : [Color(hex: 0x8DB5DA), Color(hex: 0xC9DBE8)]
            gc.fill(Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.5)))
            gc.fill(Path(CGRect(x: 0, y: h * 0.5, width: w, height: h * 0.5)),
                    with: .color(night ? Color(hex: 0x1B2119) : Color(hex: 0x7C7A4C)))
            var porch = Path()
            porch.move(to: .zero)
            porch.addLine(to: CGPoint(x: w * 0.34, y: 0))
            porch.addLine(to: CGPoint(x: w * 0.12, y: h))
            porch.addLine(to: CGPoint(x: 0, y: h))
            porch.closeSubpath()
            gc.fill(porch, with: .color(night ? Color(hex: 0xC9C7B8) : Color(hex: 0x3B3F46)))
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .accessibilityHidden(true)
    }
}
