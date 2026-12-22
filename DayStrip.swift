import AppKit
import EventKit

private let ink = NSColor(calibratedRed: 0.88, green: 0.91, blue: 0.95, alpha: 1)
private let muted = NSColor(calibratedRed: 0.54, green: 0.60, blue: 0.68, alpha: 1)
private let surface = NSColor(calibratedRed: 0.075, green: 0.095, blue: 0.13, alpha: 1)
private let accent = NSColor(calibratedRed: 1, green: 0.37, blue: 0.33, alpha: 1)

// Monochrome menu bar logo: time blocks and the current-time line from the app icon.
// Drawn in code so it stays sharp at any scale; as a template image macOS tints it for the menu bar.
private func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
        NSColor.black.setFill()
        for r in [NSRect(x: 5, y: 1.5, width: 11, height: 4.5), NSRect(x: 5, y: 7, width: 11, height: 2.5), NSRect(x: 5, y: 13.5, width: 11, height: 3)] {
            NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1).fill()
        }
        NSBezierPath(roundedRect: NSRect(x: 2, y: 10.75, width: 15, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
        NSBezierPath(ovalIn: NSRect(x: 0.75, y: 9.5, width: 4, height: 4)).fill()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "DayStrip"
    return image
}

final class StripWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

struct ScheduleItem {
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let color: NSColor
}

// Which part of the day the strip shows.
struct TimeRange: Equatable {
    enum Mode: String { case fixed, centered }
    var mode = Mode.fixed
    var startHour = 0       // fixed mode: 0...23
    var endHour = 24        // fixed mode: startHour+1...24
    var scopeHours = 12     // centered mode: even, 2...24

    static func load(_ d: UserDefaults = .standard) -> TimeRange {
        var r = TimeRange()
        r.mode = d.string(forKey: "rangeMode").flatMap(Mode.init) ?? r.mode
        r.startHour = min(23, max(0, d.object(forKey: "rangeStart") as? Int ?? r.startHour))
        r.endHour = min(24, max(r.startHour+1, d.object(forKey: "rangeEnd") as? Int ?? r.endHour))
        r.scopeHours = min(24, max(2, (d.object(forKey: "scopeHours") as? Int ?? r.scopeHours) / 2 * 2))
        return r
    }
    func save(_ d: UserDefaults = .standard) {
        d.set(mode.rawValue, forKey: "rangeMode")
        d.set(startHour, forKey: "rangeStart")
        d.set(endHour, forKey: "rangeEnd")
        d.set(scopeHours, forKey: "scopeHours")
    }
    func interval(now: Date, calendar cal: Calendar = .current) -> (start: Date, end: Date) {
        if mode == .centered {
            let half = TimeInterval(scopeHours) * 1800
            return (now.addingTimeInterval(-half), now.addingTimeInterval(half))
        }
        let day = cal.startOfDay(for: now)
        func at(_ hour: Int) -> Date {
            if hour >= 24 { return cal.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400) }
            return cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        }
        return (at(startHour), at(endHour))
    }
}

// Slider with two handles for choosing the first and last visible hour.
final class RangeSlider: NSView {
    var startHour = 0 { didSet { needsDisplay = true } }
    var endHour = 24 { didSet { needsDisplay = true } }
    var onChange: ((Int, Int) -> Void)?
    private var draggingStart = true
    private let inset: CGFloat = 12
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func x(_ hour: Int) -> CGFloat { inset + CGFloat(hour)/24 * (bounds.width - inset*2) }
    private func hour(at event: NSEvent) -> Int {
        let p = convert(event.locationInWindow, from: nil)
        return min(24, max(0, Int(((p.x - inset) / (bounds.width - inset*2) * 24).rounded())))
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.tertiaryLabelColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: inset, y: 10, width: bounds.width-inset*2, height: 4), xRadius: 2, yRadius: 2).fill()
        NSColor.controlAccentColor.setFill()
        NSBezierPath(rect: NSRect(x: x(startHour), y: 10, width: x(endHour)-x(startHour), height: 4)).fill()
        for h in [startHour, endHour] {
            NSBezierPath(ovalIn: NSRect(x: x(h)-8, y: 4, width: 16, height: 16)).fill()
        }
        let p = NSMutableParagraphStyle(); p.alignment = .center
        for h in 0...24 {
            (String(h) as NSString).draw(in: NSRect(x: x(h)-10, y: 26, width: 20, height: 12), withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: p])
        }
    }
    override func mouseDown(with event: NSEvent) {
        let h = hour(at: event)
        draggingStart = abs(h - startHour) < abs(h - endHour) || (abs(h - startHour) == abs(h - endHour) && h < startHour)
        drag(to: h)
    }
    override func mouseDragged(with event: NSEvent) { drag(to: hour(at: event)) }
    private func drag(to h: Int) {
        let old = (startHour, endHour)
        if draggingStart { startHour = min(h, endHour-1) } else { endHour = max(h, startHour+1) }
        if old != (startHour, endHour) { onChange?(startHour, endHour) }
    }
}

final class SettingsView: NSView {
    private(set) var range: TimeRange
    var onChange: ((TimeRange) -> Void)?
    private let mode = NSSegmentedControl(labels: ["표시 시간대 직접 지정", "현재 시각 가운데 고정"], trackingMode: .selectOne, target: nil, action: nil)
    private let slider = RangeSlider()
    private let scope = NSSlider(value: 12, minValue: 2, maxValue: 24, target: nil, action: nil)
    private let value = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")

    init(range: TimeRange) {
        self.range = range
        super.init(frame: NSRect(x: 0, y: 0, width: 560, height: 180))
        mode.frame = NSRect(x: 20, y: 136, width: 520, height: 24)
        value.frame = NSRect(x: 20, y: 98, width: 520, height: 20)
        value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        value.alignment = .center
        slider.frame = NSRect(x: 20, y: 48, width: 520, height: 40)
        scope.frame = NSRect(x: 32, y: 56, width: 496, height: 28)
        scope.numberOfTickMarks = 12
        scope.allowsTickMarkValuesOnly = true
        hint.frame = NSRect(x: 20, y: 18, width: 520, height: 17)
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        for v in [mode, value, slider, scope, hint] as [NSView] { addSubview(v) }

        mode.selectedSegment = range.mode == .fixed ? 0 : 1
        slider.startHour = range.startHour; slider.endHour = range.endHour
        scope.integerValue = range.scopeHours
        mode.target = self; mode.action = #selector(modeChanged)
        scope.target = self; scope.action = #selector(scopeChanged)
        slider.onChange = { [weak self] start, end in
            self?.range.startHour = start; self?.range.endHour = end; self?.changed()
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func modeChanged() { range.mode = mode.selectedSegment == 0 ? .fixed : .centered; changed() }
    @objc private func scopeChanged() { range.scopeHours = Int((scope.doubleValue/2).rounded())*2; changed() }
    private func changed() { refresh(); onChange?(range) }
    private func refresh() {
        let fixed = range.mode == .fixed
        slider.isHidden = !fixed; scope.isHidden = fixed
        value.stringValue = fixed
            ? String(format: "%02d:00 – %02d:00", range.startHour, range.endHour)
            : "\(range.scopeHours)시간 (현재 시각 기준 앞뒤 \(range.scopeHours/2)시간)"
        hint.stringValue = fixed ? "양쪽 손잡이를 끌어 표시할 시간대를 정합니다." : "빨간 현재 시각선은 가운데에 고정되고 시간표가 움직입니다."
    }
}

final class StripView: NSView {
    var range = TimeRange() { didSet { needsDisplay = true } }
    var items: [ScheduleItem] = [] { didSet { needsDisplay = true } }
    var message: String? { didSet { needsDisplay = true } }
    var demo = false { didSet { needsDisplay = true } }
    var use12Hour = false
    var menuProvider: (() -> NSMenu)?
    private var hits: [(NSRect, String)] = []
    private var lastTooltip: String?
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    private func label(_ s: String, _ rect: NSRect, size: CGFloat, color: NSColor = ink, weight: NSFont.Weight = .regular, align: NSTextAlignment = .left) {
        guard rect.width > 0, rect.height > 0 else { return }
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = .byTruncatingTail
        (s as NSString).draw(in: rect, withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p])
    }
    private func fill(_ rect: NSRect, _ color: NSColor, radius: CGFloat = 0) {
        guard rect.width > 0, rect.height > 0 else { return }
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    private func time(_ date: Date) -> String {
        // POSIX locale keeps the system's 12/24-hour preference from overriding this format.
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = use12Hour ? "h:mm" : "HH:mm"; return f.string(from: date)
    }
    override func draw(_ dirtyRect: NSRect) {
        surface.setFill(); bounds.fill()
        hits.removeAll()
        let w = bounds.width, h = bounds.height
        let now = Date()
        let cal = Calendar.current
        let day = cal.startOfDay(for: now)
        guard let endDay = cal.date(byAdding: .day, value: 1, to: day), w >= 32, h >= 100 else { return }
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "M/d EEE"
        label(f.string(from: now), NSRect(x: 4, y: 8, width: w-8, height: 17), size: w < 90 ? 10 : 12, weight: .semibold, align: .center)
        label(demo ? "DEMO" : time(now), NSRect(x: 3, y: 26, width: w-6, height: 15), size: 10, color: muted, align: .center)

        if let message = message {
            label(message, NSRect(x: 4, y: 45, width: w-8, height: 40), size: 10, color: muted, align: .center)
        }
        let allDay = items.filter { $0.allDay && $0.end > day && $0.start < endDay }
        let allCount = min(allDay.count, 3)
        for (i, ev) in allDay.prefix(allCount).enumerated() {
            let r = NSRect(x: 5, y: 45 + CGFloat(i)*16, width: w-10, height: 14)
            fill(r, ev.color.withAlphaComponent(0.28), radius: 3)
            label(ev.title, r.insetBy(dx: 3, dy: 0), size: 9)
            hits.append((r, "종일 · " + ev.title))
        }
        if allDay.count > allCount {
            label("+\(allDay.count-allCount)", NSRect(x: 5, y: 45+CGFloat(allCount)*16, width: w-10, height: 15), size: 9, color: muted, align: .center)
        }
        let top: CGFloat = 49 + CGFloat(allCount + (allDay.count > allCount ? 1 : 0))*16 + (message == nil ? 0 : 22)
        let bottom = h-12
        guard bottom > top + 30 else { return }
        let (from, to) = range.interval(now: now, calendar: cal)
        let span = max(1, to.timeIntervalSince(from))
        func y(_ d: Date) -> CGFloat { top + CGFloat(min(1, max(0, d.timeIntervalSince(from)/span))) * (bottom-top) }
        let compact = w <= 100
        let gutter: CGFloat = compact ? 23 : 32
        let areaW = max(1, w-gutter-5)
        let gridColor = NSColor.white.withAlphaComponent(0.085)
        let labelEvery = (bottom-top) / CGFloat(span/3600) < 23 ? 2 : 1

        fill(NSRect(x: gutter, y: top, width: 1, height: bottom-top), gridColor)
        // Start on the hour boundary at or before the top edge.
        var t = cal.dateInterval(of: .hour, for: from)?.start ?? from
        var tick = 0
        while t <= to && tick < 30 {
            if t >= from {
                let ty = y(t)
                fill(NSRect(x: gutter, y: ty, width: areaW, height: 0.7), gridColor)
                var hour = cal.component(.hour, from: t)
                if hour % labelEvery == 0 {
                    if t == endDay && range.mode == .fixed { hour = 24 }
                    let number = use12Hour ? String((hour + 11) % 12 + 1) : String(format: "%02d", hour)
                    let stamp = compact ? number : "\(number):00"
                    label(stamp, NSRect(x: 2, y: ty-5, width: gutter-5, height: 13), size: compact ? 9 : 9.5, color: muted, align: .right)
                }
            }
            guard let next = cal.date(byAdding: .hour, value: 1, to: t), next > t else { break }
            t = next
            tick += 1
        }
        let nowY = y(now)
        fill(NSRect(x: gutter+1, y: top, width: areaW-1, height: max(0, nowY-top)), NSColor.black.withAlphaComponent(0.12))

        // Assign simultaneous events to separate horizontal lanes.
        let timed = items.filter { !$0.allDay && $0.end > from && $0.start < to }.sorted {
            $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start
        }
        var groups: [[ScheduleItem]] = []
        var groupEnd = from
        for ev in timed {
            if groups.isEmpty || ev.start >= groupEnd {
                groups.append([ev]); groupEnd = ev.end
            } else {
                groups[groups.count-1].append(ev); groupEnd = max(groupEnd, ev.end)
            }
        }
        for group in groups {
            var ends: [Date] = []
            var placements: [(ScheduleItem, Int)] = []
            for ev in group {
                if let slot = ends.firstIndex(where: { $0 <= ev.start }) {
                    ends[slot] = ev.end; placements.append((ev, slot))
                } else {
                    placements.append((ev, ends.count)); ends.append(ev.end)
                }
            }
            let lane = areaW / CGFloat(max(1, ends.count))
            for (ev, slot) in placements {
                let ey = y(ev.start)
                let r = NSRect(x: gutter+CGFloat(slot)*lane+1, y: ey+1, width: max(1,lane-2), height: max(2,min(bottom-ey, y(ev.end)-ey)-2))
                let old = ev.end <= now
                fill(r, ev.color.withAlphaComponent(old ? 0.30 : 0.66), radius: 3)
                if r.width > 8 { fill(NSRect(x: r.minX, y: r.minY+2, width: 2, height: max(0,r.height-4)), ev.color.withAlphaComponent(old ? 0.6 : 1), radius: 1) }
                if r.height >= 13 && r.width > 25 {
                    label(ev.title, NSRect(x: r.minX+5, y: r.minY+2, width: r.width-7, height: 13), size: 9, color: old ? muted : ink, weight: .medium)
                    if r.height >= 30 && r.width > 40 {
                        label(time(ev.start), NSRect(x: r.minX+5, y: r.minY+15, width: r.width-7, height: 12), size: 9, color: ink.withAlphaComponent(0.77))
                    }
                }
                hits.append((r, "\(time(ev.start))–\(time(ev.end)) · \(ev.title)"))
            }
        }
        if now >= from && now <= to {
            fill(NSRect(x: gutter-2, y: nowY, width: areaW+2, height: 1.5), accent)
            fill(NSRect(x: gutter-4, y: nowY-2, width: 5, height: 5), accent, radius: 2.5)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseMoved, .mouseEnteredAndExited], owner: self, userInfo: nil))
    }
    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let text = hits.last(where: { $0.0.contains(p) })?.1
        if text != lastTooltip { toolTip = text; lastTooltip = text }
    }
    override func mouseExited(with event: NSEvent) { toolTip = nil; lastTooltip = nil }
    override func rightMouseDown(with event: NSEvent) {
        if let menu = menuProvider?() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let item = hits.last(where: { $0.0.contains(p) }) {
            let vc = NSViewController()
            let text = NSTextField(wrappingLabelWithString: item.1)
            text.font = .systemFont(ofSize: 13)
            text.textColor = .labelColor
            text.frame = NSRect(x: 12, y: 12, width: 236, height: 64)
            let v = NSView(frame: NSRect(x: 0,y: 0,width: 260,height: 88)); v.addSubview(text); vc.view = v
            let pop = NSPopover(); pop.contentViewController = vc; pop.contentSize = v.frame.size
            pop.behavior = .transient
            activePopover?.close(); activePopover = pop
            pop.show(relativeTo: item.0, of: self, preferredEdge: .maxX)
        } else {
            super.mouseDown(with: event)
        }
    }
    private var activePopover: NSPopover?
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = EKEventStore()
    private let view = StripView()
    private var window: StripWindow!
    private var status: NSStatusItem!
    private var refreshTimer: Timer?
    private var clockTimer: Timer?
    private var observer: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var dateKey = Calendar.current.startOfDay(for: Date())
    private var demoMode = false
    private var floating = true
    private var selectedCalendarID: String? = UserDefaults.standard.string(forKey: "calendarID")
    private var width: CGFloat = 112
    private var sideLeft = true
    private var showInDock = UserDefaults.standard.object(forKey: "showInDock") as? Bool ?? true
    private var use12Hour = UserDefaults.standard.bool(forKey: "use12Hour")
    private var timeRange = TimeRange.load()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let saved = UserDefaults.standard.double(forKey: "stripWidth")
        if saved >= 60 && saved <= 240 { width = CGFloat(saved) }
        let screen = NSScreen.main ?? NSScreen.screens.first!
        window = StripWindow(contentRect: NSRect(x: screen.visibleFrame.minX, y: screen.visibleFrame.minY, width: width, height: screen.visibleFrame.height), styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        window.title = "DayStrip"
        window.minSize = NSSize(width: 60, height: 180)
        window.contentView = view
        window.backgroundColor = surface
        window.isOpaque = true
        window.isMovableByWindowBackground = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.acceptsMouseMovedEvents = true
        view.autoresizingMask = [.width, .height]
        view.use12Hour = use12Hour
        view.range = timeRange
        view.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        installMenus()
        applyDockVisibility()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = menuBarIcon()
        status.button?.target = self
        status.button?.action = #selector(showMenu)
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in self?.reload() }
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.position() }
        clockTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let today = Calendar.current.startOfDay(for: Date())
            if today != self.dateKey {
                self.dateKey = today; self.reload()
            }
            self.view.needsDisplay = true
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.reload() }
        requestAccess()
    }
    private func installMenus() {
        let main = NSMenu()
        let item = NSMenuItem()
        let menu = NSMenu(title: "DayStrip")
        menu.addItem(command("설정…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = menu
        main.addItem(item)
        NSApp.mainMenu = main
    }
    @objc private func showMenu() {
        status.menu = makeMenu()
        status.button?.performClick(nil)
        status.menu = nil
    }
    private func command(_ title: String, _ action: Selector, value: Any? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.representedObject = value
        return item
    }
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(command("DayStrip 표시", #selector(showWindow)))
        menu.addItem(command("설정…", #selector(showSettings), key: ","))
        menu.addItem(command("왼쪽에 배치", #selector(dockLeft)))
        menu.addItem(command("오른쪽에 배치", #selector(dockRight)))
        let sizes = NSMenu()
        for n in [60, 80, 100, 112, 140, 180, 220] {
            let i = command("\(n) pt", #selector(setWidth(_:)), value: n)
            i.state = width == CGFloat(n) ? .on : .off
            sizes.addItem(i)
        }
        let sizesItem = NSMenuItem(title: "너비", action: nil, keyEquivalent: "")
        sizesItem.submenu = sizes; menu.addItem(sizesItem)
        let floatingItem = command("항상 위에 표시", #selector(toggleFloating))
        floatingItem.state = floating ? .on : .off
        menu.addItem(floatingItem)
        let dockItem = command("Dock에 아이콘 표시", #selector(toggleDockIcon))
        dockItem.state = showInDock ? .on : .off
        menu.addItem(dockItem)
        let hourItem = command("12시간제로 표시", #selector(toggle12Hour))
        hourItem.state = use12Hour ? .on : .off
        menu.addItem(hourItem)
        menu.addItem(.separator())
        let calendars = NSMenu()
        let all = command("모든 동기화된 캘린더", #selector(selectCalendar(_:)))
        all.state = selectedCalendarID == nil ? .on : .off
        calendars.addItem(all)
        if hasAccess {
            for cal in store.calendars(for: .event).sorted(by: { $0.title < $1.title }) {
                let i = command("\(cal.title) · \(cal.source.title)", #selector(selectCalendar(_:)), value: cal.calendarIdentifier)
                i.state = cal.calendarIdentifier == selectedCalendarID ? .on : .off
                calendars.addItem(i)
            }
        }
        let calItem = NSMenuItem(title: "표시할 캘린더", action: nil, keyEquivalent: "")
        calItem.submenu = calendars; menu.addItem(calItem)
        menu.addItem(command("캘린더 권한 확인", #selector(requestAccess)))
        menu.addItem(command("일정 새로 고침", #selector(reload)))
        let d = command("예시 일정 보기", #selector(toggleDemo))
        d.state = demoMode ? .on : .off; menu.addItem(d)
        menu.addItem(command("기본 캘린더 열기", #selector(openCalendar)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }
    @objc private func showWindow() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    @objc private func showSettings() {
        if settingsWindow == nil {
            let content = SettingsView(range: timeRange)
            content.onChange = { [weak self] range in
                self?.timeRange = range; range.save(); self?.view.range = range
            }
            let w = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "DayStrip 설정"
            w.contentView = content
            w.isReleasedWhenClosed = false
            w.level = .floating
            w.center()
            settingsWindow = w
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func dockLeft() { sideLeft = true; position(); showWindow() }
    @objc private func dockRight() { sideLeft = false; position(); showWindow() }
    @objc private func setWidth(_ sender: NSMenuItem) {
        guard let n = sender.representedObject as? Int else { return }
        width = CGFloat(n); UserDefaults.standard.set(n, forKey: "stripWidth"); position()
    }
    @objc private func toggleFloating() {
        floating.toggle(); window.level = floating ? .floating : .normal; window.orderFront(nil)
    }
    private func applyDockVisibility() {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
    }
    @objc private func toggleDockIcon() {
        showInDock.toggle(); UserDefaults.standard.set(showInDock, forKey: "showInDock")
        applyDockVisibility()
        // Changing the policy can drop focus, so bring the strip forward again.
        DispatchQueue.main.async { [weak self] in self?.showWindow() }
    }
    @objc private func toggle12Hour() {
        use12Hour.toggle(); UserDefaults.standard.set(use12Hour, forKey: "use12Hour")
        view.use12Hour = use12Hour; view.needsDisplay = true
    }
    private func position() {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let f = screen.visibleFrame
        let x = sideLeft ? f.minX : f.maxX-width
        window.setFrame(NSRect(x: x,y: f.minY,width: width,height: f.height), display: true)
    }
    private var hasAccess: Bool {
        if #available(macOS 14.0, *) { return EKEventStore.authorizationStatus(for: .event) == .fullAccess }
        return EKEventStore.authorizationStatus(for: .event) == .authorized
    }
    @objc private func requestAccess() {
        if hasAccess { reload(); return }
        view.message = "권한 필요"
        let completion: (Bool, Error?) -> Void = { [weak self] _,_ in
            DispatchQueue.main.async { self?.reload() }
        }
        if #available(macOS 14.0, *) { store.requestFullAccessToEvents(completion: completion) }
        else { store.requestAccess(to: .event, completion: completion) }
    }
    @objc private func selectCalendar(_ sender: NSMenuItem) {
        selectedCalendarID = sender.representedObject as? String
        if let selected = selectedCalendarID { UserDefaults.standard.set(selected, forKey: "calendarID") }
        else { UserDefaults.standard.removeObject(forKey: "calendarID") }
        demoMode = false; reload()
    }
    @objc private func toggleDemo() { demoMode.toggle(); reload() }
    @objc private func openCalendar() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        }
    }
    @objc private func reload() {
        view.demo = demoMode
        let day = Calendar.current.startOfDay(for: Date())
        // The centered mode can reach up to 12 hours into yesterday or tomorrow.
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: day),
              let dayAfter = Calendar.current.date(byAdding: .day, value: 2, to: day) else { return }
        if demoMode {
            func at(_ hour: Int, _ minute: Int = 0) -> Date { Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
            view.message = nil
            view.items = [
                ScheduleItem(title: "공부", start: at(9), end: at(11), allDay: false, color: .systemBlue),
                ScheduleItem(title: "점심", start: at(12), end: at(13), allDay: false,color: .systemTeal),
                ScheduleItem(title: "청소", start: at(15, 30), end: at(17), allDay: false,color: .systemGreen),
                ScheduleItem(title: "약속", start: at(18), end: at(20), allDay: false,color: .systemPurple)
            ]; return
        }
        guard hasAccess else { view.items = []; view.message = "권한 필요"; return }
        var calendars: [EKCalendar]? = nil
        if let id = selectedCalendarID {
            guard let chosen = store.calendar(withIdentifier: id) else { view.items = []; view.message = "캘린더 없음"; return }
            calendars = [chosen]
        }
        let predicate = store.predicateForEvents(withStart: yesterday, end: dayAfter, calendars: calendars)
        view.items = store.events(matching: predicate).filter { $0.status != .canceled }.map {
            ScheduleItem(title: $0.title ?? "일정", start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, color: NSColor(cgColor: $0.calendar.cgColor) ?? .systemBlue)
        }
        view.message = nil
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
