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
    struct Event: Identifiable {
        let id = UUID()
        let title: String
        let time: String
        let length: String
        let night: Bool
        let day: String
    }

    private let events: [Event] = [
        Event(title: "Dog bark", time: "9:48:07 AM", length: "10s", night: false, day: "Today"),
        Event(title: "Motion • Zone 1", time: "8:05:03 AM", length: "12s", night: false, day: "Today"),
        Event(title: "Motion • Zone 1", time: "6:55:31 AM", length: "5s", night: true, day: "Today"),
        Event(title: "Motion • Zone 1", time: "10:22:38 PM", length: "53s", night: true, day: "Yesterday"),
        Event(title: "Person seen", time: "7:41:12 PM", length: "21s", night: true, day: "Yesterday"),
    ]

    @State private var timeline = false
    private let panel = Color(hex: 0x414450)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                if timeline { timelineBody } else { listBody }
            }
            bottomBar
        }
        .background(panel)
        .foregroundStyle(.white)
    }

    private var todayCount: Int { events.filter { $0.day == "Today" }.count }

    private var header: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.nest(21))
                Text("\(todayCount) events").font(.nest(14)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Image("cam-filter").resizable().scaledToFit().frame(width: 24, height: 24)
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
                if day == "Yesterday" {
                    Text(day).font(.nest(19)).padding(.horizontal, 14).padding(.vertical, 18)
                }
                ForEach(events.filter { $0.day == day }) { event in
                    HStack(spacing: 14) {
                        EventThumb(night: event.night)
                            .frame(width: 196, height: 100)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title).font(.nest(19))
                            Text(event.time).font(.nest(14)).foregroundStyle(.white.opacity(0.4))
                            Text(event.length).font(.nest(14)).foregroundStyle(.white.opacity(0.4))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: Timeline

    private var timelineBody: some View {
        VStack(spacing: 0) {
            ForEach(events.filter { $0.day == "Today" }) { event in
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
            }
        }
        .padding(.top, 4)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            barItem("60 DAYS") { Image("cam-days").resizable().scaledToFit() }
            barItem("GO LIVE") { Image("cam-golive").resizable().scaledToFit() }
            barItem("NEW CLIP") { Image(systemName: "film").resizable().scaledToFit() }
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
