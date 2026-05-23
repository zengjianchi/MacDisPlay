import Cocoa
import CoreGraphics

class FlippedView: NSView {
    override var isFlipped: Bool { return true }
}

class ResolutionRowView: NSView {
    let mode: CGDisplayMode
    let displayID: CGDirectDisplayID
    let isHiDPI: Bool
    let isSelected: Bool
    
    var isHovered = false {
        didSet {
            needsDisplay = true
        }
    }
    
    private var trackingArea: NSTrackingArea?
    
    init(displayID: CGDirectDisplayID, mode: CGDisplayMode, isSelected: Bool, width: CGFloat) {
        self.displayID = displayID
        self.mode = mode
        self.isSelected = isSelected
        self.isHiDPI = mode.pixelWidth > mode.width
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 22))
        autoresizingMask = [.width]
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func updateTrackingAreas() {
        if let ta = trackingArea {
            removeTrackingArea(ta)
        }
        let opts: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        trackingArea = NSTrackingArea(rect: bounds, options: opts, owner: self, userInfo: nil)
        addTrackingArea(trackingArea!)
        super.updateTrackingAreas()
    }
    
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
    
    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }
    
    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }
    
    override func mouseDown(with event: NSEvent) {
        // Accept mouse down
    }
    
    override func mouseUp(with event: NSEvent) {
        let success = DisplayManager.shared.setResolution(for: displayID, mode: mode)
        print("ResolutionRowView: setResolution success: \(success)")
        
        if let menuItem = self.enclosingMenuItem, let menu = menuItem.menu {
            menu.cancelTracking()
        }
    }
    
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        if isHovered {
            if #available(macOS 10.14, *) {
                NSColor.selectedContentBackgroundColor.setFill()
            } else {
                NSColor.selectedMenuItemColor.setFill()
            }
            bounds.fill()
        }
        
        // Draw checkmark
        if isSelected {
            let checkAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
                .foregroundColor: isHovered ? NSColor.selectedMenuItemTextColor : NSColor.labelColor
            ]
            let checkStr = "✓"
            checkStr.draw(at: NSPoint(x: 8, y: 4), withAttributes: checkAttrs)
        }
        
        // Draw resolution text
        let mainAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: isSelected ? .bold : .regular),
            .foregroundColor: isHovered ? NSColor.selectedMenuItemTextColor : NSColor.labelColor
        ]
        
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .regular),
            .foregroundColor: isHovered ? NSColor.selectedMenuItemTextColor.withAlphaComponent(0.8) : NSColor.secondaryLabelColor
        ]
        
        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
            .foregroundColor: isHovered ? NSColor.selectedMenuItemTextColor : NSColor.systemBlue
        ]
        
        let xOffset: CGFloat = 24
        let yOffset: CGFloat = 4
        
        let resStr = "\(mode.width) × \(mode.height)"
        let resSize = resStr.size(withAttributes: mainAttrs)
        resStr.draw(at: NSPoint(x: xOffset, y: yOffset), withAttributes: mainAttrs)
        
        var nextX = xOffset + resSize.width + 8
        
        if mode.refreshRate > 0 {
            let hzStr = "\(Int(mode.refreshRate))Hz"
            let hzSize = hzStr.size(withAttributes: subAttrs)
            hzStr.draw(at: NSPoint(x: nextX, y: yOffset + 0.5), withAttributes: subAttrs)
            nextX += hzSize.width + 8
        }
        
        if isHiDPI {
            let badgeStr = "HiDPI"
            badgeStr.draw(at: NSPoint(x: nextX, y: yOffset + 1.5), withAttributes: badgeAttrs)
        } else {
            let badgeStr = "1x"
            badgeStr.draw(at: NSPoint(x: nextX, y: yOffset + 0.5), withAttributes: subAttrs)
        }
    }
}

class ResolutionScrollAreaView: NSView {
    let scrollView = NSScrollView()
    let stackView = NSStackView()
    
    init(displayID: CGDirectDisplayID, modes: [CGDisplayMode], currentMode: CGDisplayMode) {
        let rowHeight: CGFloat = 22
        let maxVisibleRows: CGFloat = 8
        let totalRows = CGFloat(modes.isEmpty ? 1 : modes.count)
        let visibleRows = min(totalRows, maxVisibleRows)
        let totalHeight = visibleRows * rowHeight + 4
        
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: totalHeight))
        
        autoresizingMask = [.width]
        
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.width, .height]
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        
        stackView.orientation = .vertical
        stackView.spacing = 0
        stackView.edgeInsets = NSEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        
        let currentIsHiDPI = currentMode.pixelWidth > currentMode.width
        
        if modes.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "无匹配此筛选条件的分辨率")
            emptyLabel.font = NSFont.systemFont(ofSize: 10, weight: .regular)
            emptyLabel.textColor = NSColor.secondaryLabelColor
            emptyLabel.alignment = .center
            emptyLabel.isBordered = false
            emptyLabel.isEditable = false
            emptyLabel.drawsBackground = false
            emptyLabel.translatesAutoresizingMaskIntoConstraints = false
            emptyLabel.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
            stackView.addArrangedSubview(emptyLabel)
        } else {
            for mode in modes {
                let isHiDPI = mode.pixelWidth > mode.width
                let rateMatch = (mode.refreshRate == 0 || currentMode.refreshRate == 0 || Int(mode.refreshRate) == Int(currentMode.refreshRate))
                let isSelected = mode.width == currentMode.width && mode.height == currentMode.height && isHiDPI == currentIsHiDPI && rateMatch
                
                let row = ResolutionRowView(displayID: displayID, mode: mode, isSelected: isSelected, width: bounds.width)
                row.translatesAutoresizingMaskIntoConstraints = false
                row.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
                stackView.addArrangedSubview(row)
            }
        }
        
        let containerHeight = totalRows * rowHeight + 4
        let containerView = FlippedView(frame: NSRect(x: 0, y: 0, width: bounds.width, height: containerHeight))
        containerView.autoresizingMask = [.width]
        containerView.addSubview(stackView)
        
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: containerView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        scrollView.documentView = containerView
        addSubview(scrollView)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

class CollapseHeaderView: NSView {
    let label = NSTextField()
    let displayID: CGDirectDisplayID
    let isCollapsed: Bool
    
    init(displayID: CGDirectDisplayID, isCollapsed: Bool, isDisabled: Bool) {
        self.displayID = displayID
        self.isCollapsed = isCollapsed
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 26))
        autoresizingMask = [.width]
        
        let text = "    可选分辨率 " + (isCollapsed ? "▶ (显示)" : "▼ (隐藏)")
        label.stringValue = text
        label.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        label.textColor = isDisabled ? NSColor.tertiaryLabelColor : NSColor.systemBlue
        label.frame = NSRect(x: 18, y: 5, width: 220, height: 16)
        label.isBordered = false
        label.isEditable = false
        label.drawsBackground = false
        
        addSubview(label)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        label.frame = NSRect(x: 18, y: 5, width: newSize.width - 36, height: 16)
    }
    
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
    
    override func mouseDown(with event: NSEvent) {
        // Accept mouseDown event to capture clicks in menu
    }
    
    override func mouseUp(with event: NSEvent) {
        if DisplayManager.shared.isDisplayDisabled(displayID: displayID) {
            return
        }
        
        if let appDelegate = AppDelegate.shared {
            let current = appDelegate.isCollapsed[displayID] ?? false
            appDelegate.isCollapsed[displayID] = !current
            appDelegate.updateMenu()
        }
    }
}

class FilterButton: NSView {
    var title: String
    var isActive: Bool = false
    var activeColor: NSColor = .systemBlue
    var onClick: () -> Void
    
    init(title: String, activeColor: NSColor, isActive: Bool, onClick: @escaping () -> Void) {
        self.title = title
        self.activeColor = activeColor
        self.isActive = isActive
        self.onClick = onClick
        super.init(frame: .zero)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4)
        if isActive {
            activeColor.withAlphaComponent(0.18).setFill()
            path.fill()
            activeColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
        } else {
            NSColor.quaternaryLabelColor.setFill()
            path.fill()
        }
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .bold),
            .foregroundColor: isActive ? activeColor : NSColor.secondaryLabelColor,
            .paragraphStyle: paragraphStyle
        ]
        
        let titleSize = self.title.size(withAttributes: attrs)
        let rect = NSRect(
            x: 0,
            y: (bounds.height - titleSize.height) / 2 - 0.5,
            width: bounds.width,
            height: titleSize.height
        )
        self.title.draw(in: rect, withAttributes: attrs)
    }
    
    override func mouseDown(with event: NSEvent) {
        // Accept mouseDown event to capture clicks in menu
    }
    
    override func mouseUp(with event: NSEvent) {
        onClick()
    }
    
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

class ResolutionFilterView: NSView {
    let label = NSTextField(labelWithString: "筛选:")
    let displayID: CGDirectDisplayID
    
    init(displayID: CGDirectDisplayID, activeFilters: Set<ResolutionFilter>) {
        self.displayID = displayID
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 32))
        autoresizingMask = [.width]
        
        // Label
        label.frame = NSRect(x: 18, y: 8, width: 30, height: 16)
        label.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        label.textColor = NSColor.secondaryLabelColor
        label.isBordered = false
        label.isEditable = false
        label.drawsBackground = false
        addSubview(label)
        
        // Define filters and their positions
        let filterConfigs: [(filter: ResolutionFilter, title: String, color: NSColor, x: CGFloat, w: CGFloat)] = [
            (.all, "全部", .labelColor, 46, 28),
            (.hidpi, "高清", .systemBlue, 78, 28),
            (.hz60, "60", .systemGreen, 110, 22),
            (.hz120, "120", .systemPurple, 136, 28),
            (.hz144, "144", .systemOrange, 168, 28),
            (.hz200Plus, "200+", .systemRed, 200, 32)
        ]
        
        for config in filterConfigs {
            let btn = FilterButton(
                title: config.title,
                activeColor: config.color,
                isActive: activeFilters.contains(config.filter),
                onClick: {
                    if let appDelegate = AppDelegate.shared {
                        var current = appDelegate.activeFilters[displayID] ?? [.all]
                        if config.filter == .all {
                            current = [.all]
                        } else {
                            if current.contains(config.filter) {
                                current.remove(config.filter)
                            } else {
                                current.insert(config.filter)
                            }
                            current.remove(.all)
                            if current.isEmpty {
                                current = [.all]
                            }
                        }
                        appDelegate.activeFilters[displayID] = current
                        appDelegate.updateMenu()
                    }
                }
            )
            btn.frame = NSRect(x: config.x, y: 7, width: config.w, height: 18)
            addSubview(btn)
        }
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

class DisplayHeaderView: NSView {
    let iconView = NSImageView()
    let nameLabel = NSTextField()
    let statusLabel = NSTextField()
    let toggleSwitch = NSSwitch()
    let displayID: CGDirectDisplayID
    let isBuiltin: Bool
    
    init(displayID: CGDirectDisplayID, name: String, isBuiltin: Bool, isDisabled: Bool) {
        self.displayID = displayID
        self.isBuiltin = isBuiltin
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 44))
        autoresizingMask = [.width]
        
        // 1. Setup Icon
        if #available(macOS 11.0, *) {
            let symbolName = isBuiltin ? "laptopcomputer" : "display"
            iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        } else {
            iconView.image = NSImage(named: NSImage.computerName)
        }
        if #available(macOS 10.14, *) {
            iconView.contentTintColor = NSColor.labelColor
        }
        iconView.frame = NSRect(x: 12, y: 10, width: 24, height: 24)
        
        // 2. Setup Name Label (Bold)
        nameLabel.stringValue = name
        nameLabel.font = NSFont.systemFont(ofSize: 12, weight: .bold)
        nameLabel.frame = NSRect(x: 44, y: 22, width: 140, height: 16)
        nameLabel.isBordered = false
        nameLabel.isEditable = false
        nameLabel.drawsBackground = false
        nameLabel.textColor = NSColor.labelColor
        
        // 3. Setup Status Label (e.g. "已启用" or "已关闭")
        statusLabel.stringValue = isDisabled ? "已关闭 (背光熄灭)" : "正常工作"
        statusLabel.font = NSFont.systemFont(ofSize: 10, weight: .regular)
        statusLabel.frame = NSRect(x: 44, y: 6, width: 140, height: 14)
        statusLabel.isBordered = false
        statusLabel.isEditable = false
        statusLabel.drawsBackground = false
        statusLabel.textColor = isDisabled ? NSColor.secondaryLabelColor : NSColor.systemGreen
        
        // 4. Setup NSSwitch
        toggleSwitch.state = isDisabled ? .off : .on
        toggleSwitch.frame = NSRect(x: 190, y: 12, width: 48, height: 20)
        
        // Target action for switch
        toggleSwitch.target = self
        toggleSwitch.action = #selector(switchToggled(_:))
        
        // Handle disable-off safety rule
        let (builtin, external) = DisplayManager.shared.getDisplays()
        var allOnline: [CGDirectDisplayID] = []
        if let b = builtin {
            allOnline.append(b)
        }
        allOnline.append(contentsOf: external)
        
        let activeCount = allOnline.filter { !DisplayManager.shared.isDisplayDisabled(displayID: $0) }.count
        if !isDisabled && activeCount <= 1 {
            toggleSwitch.isEnabled = false
        }
        
        addSubview(iconView)
        addSubview(nameLabel)
        addSubview(statusLabel)
        addSubview(toggleSwitch)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let w = newSize.width
        iconView.frame = NSRect(x: 12, y: 10, width: 24, height: 24)
        
        let switchW: CGFloat = 48
        let switchH: CGFloat = 20
        toggleSwitch.frame = NSRect(x: w - switchW - 18, y: 12, width: switchW, height: switchH)
        
        let labelW = w - 44 - switchW - 28
        nameLabel.frame = NSRect(x: 44, y: 22, width: labelW, height: 16)
        statusLabel.frame = NSRect(x: 44, y: 6, width: labelW, height: 14)
    }
    
    @objc func switchToggled(_ sender: NSSwitch) {
        let success = DisplayManager.shared.toggleDisplay(displayID)
        if success {
            AppDelegate.shared?.updateMenu()
        } else {
            sender.state = sender.state == .on ? .off : .on
        }
    }
    
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
    
    override func mouseDown(with event: NSEvent) {
        // Accept mouseDown event
    }
    
    override func mouseUp(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        if toggleSwitch.frame.contains(localPoint) {
            return
        }
        
        if let appDelegate = AppDelegate.shared {
            let current = appDelegate.isDisplayCollapsed[displayID] ?? false
            appDelegate.isDisplayCollapsed[displayID] = !current
            appDelegate.updateMenu()
        }
    }
}

class BrightnessSliderView: NSView {
    let slider = NSSlider()
    let iconLow = NSImageView()
    let iconHigh = NSImageView()
    let percentLabel = NSTextField()
    let displayID: CGDirectDisplayID
    
    init(displayID: CGDirectDisplayID, initialValue: Float) {
        self.displayID = displayID
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 30))
        autoresizingMask = [.width]
        
        // Small sun icon on the left
        if #available(macOS 11.0, *) {
            iconLow.image = NSImage(systemSymbolName: "sun.min", accessibilityDescription: nil)
        } else {
            iconLow.image = NSImage(named: NSImage.slideshowTemplateName)
        }
        if #available(macOS 10.14, *) {
            iconLow.contentTintColor = NSColor.secondaryLabelColor
        }
        iconLow.frame = NSRect(x: 18, y: 7, width: 14, height: 14)
        
        // Slider in the middle
        slider.frame = NSRect(x: 40, y: 5, width: 145, height: 20)
        slider.minValue = 0.0
        slider.maxValue = 1.0
        slider.doubleValue = Double(initialValue)
        slider.target = self
        slider.action = #selector(sliderChanged(_:))
        
        // Large sun icon on the right
        if #available(macOS 11.0, *) {
            iconHigh.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)
        } else {
            iconHigh.image = NSImage(named: NSImage.slideshowTemplateName)
        }
        if #available(macOS 10.14, *) {
            iconHigh.contentTintColor = NSColor.secondaryLabelColor
        }
        iconHigh.frame = NSRect(x: 190, y: 7, width: 14, height: 14)
        
        // Percentage label
        percentLabel.frame = NSRect(x: 210, y: 5, width: 35, height: 20)
        percentLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        percentLabel.textColor = NSColor.secondaryLabelColor
        percentLabel.stringValue = "\(Int(initialValue * 100))%"
        percentLabel.isBordered = false
        percentLabel.isEditable = false
        percentLabel.drawsBackground = false
        
        addSubview(iconLow)
        addSubview(slider)
        addSubview(iconHigh)
        addSubview(percentLabel)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let w = newSize.width
        iconLow.frame = NSRect(x: 18, y: 7, width: 14, height: 14)
        
        let percentW: CGFloat = 35
        percentLabel.frame = NSRect(x: w - percentW - 18, y: 5, width: percentW, height: 20)
        
        iconHigh.frame = NSRect(x: percentLabel.frame.origin.x - 20, y: 7, width: 14, height: 14)
        
        let sliderX: CGFloat = 40
        let sliderW = iconHigh.frame.origin.x - sliderX - 6
        slider.frame = NSRect(x: sliderX, y: 5, width: sliderW, height: 20)
    }
    
    @objc func sliderChanged(_ sender: NSSlider) {
        let val = Float(sender.doubleValue)
        percentLabel.stringValue = "\(Int(val * 100))%"
        DisplayManager.shared.cancelPendingBrightnessTasks(for: displayID)
        _ = DisplayManager.shared.setBrightness(for: displayID, level: val)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate?
    
    var statusItem: NSStatusItem!
    
    // UI states
    var activeFilters: [CGDirectDisplayID: Set<ResolutionFilter>] = [:]
    var isCollapsed: [CGDirectDisplayID: Bool] = [:]
    var isDisplayCollapsed: [CGDirectDisplayID: Bool] = [:]
    var displayNamesCache: [CGDirectDisplayID: String] = [:]
    
    // User Defaults keys
    private let autoDisableKey = "autoDisableWhenConnected"
    private var lastExternalCount: Int = 0
    
    private var autoDisableWhenConnected: Bool {
        get {
            return UserDefaults.standard.bool(forKey: autoDisableKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: autoDisableKey)
        }
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        
        // Setup status item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = NSMenu() // Persist a single NSMenu instance
        
        if let button = statusItem.button {
            var loadedImage: NSImage? = nil
            if #available(macOS 11.0, *) {
                loadedImage = NSImage(systemSymbolName: "laptopcomputer.and.display", accessibilityDescription: "Display Switcher")
                if loadedImage == nil {
                    loadedImage = NSImage(systemSymbolName: "display", accessibilityDescription: "Display Switcher")
                }
            }
            if loadedImage == nil {
                loadedImage = NSImage(named: NSImage.computerName)
            }
            
            if let img = loadedImage {
                img.isTemplate = true
                button.image = img
            } else {
                print("Warning: Could not load status bar image. Falling back to text title.")
                button.title = "🖥️"
            }
        }
        
        // Register display reconfiguration callback
        let result = CGDisplayRegisterReconfigurationCallback(displayReconfigCallback, nil)
        if result != .success {
            print("Warning: Failed to register display reconfiguration callback: \(result)")
        }
        
        // Initial setup and check
        let (builtin, external) = DisplayManager.shared.getDisplays()
        lastExternalCount = external.count
        
        var allDisplays = external
        if let b = builtin {
            allDisplays.append(b)
        }
        
        // Restore saved brightness on startup
        for d in allDisplays {
            if !DisplayManager.shared.isDisplayDisabled(displayID: d) {
                if let savedVal = DisplayManager.shared.getBrightness(for: d) {
                    _ = DisplayManager.shared.setBrightness(for: d, level: savedVal)
                }
            }
        }
        
        if autoDisableWhenConnected && !external.isEmpty {
            if let b = builtin {
                _ = DisplayManager.shared.disableDisplay(b)
            }
        }
        
        updateMenu()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        let (builtin, external) = DisplayManager.shared.getDisplays()
        var allDisplays = external
        if let b = builtin {
            allDisplays.append(b)
        }
        for d in allDisplays {
            if DisplayManager.shared.isDisplayDisabled(displayID: d) {
                print("Application terminating. Restoring display \(d) for safety...")
                _ = DisplayManager.shared.enableDisplay(d)
            }
            // Restore gamma tables for safety
            _ = DisplayManager.shared.restoreSoftwareGamma(for: d)
        }
        CGDisplayRemoveReconfigurationCallback(displayReconfigCallback, nil)
    }
    
    // Get localized display name
    private func getDisplayName(for displayID: CGDirectDisplayID) -> String {
        if CGDisplayIsBuiltin(displayID) != 0 {
            return "内建视网膜显示屏"
        }
        for screen in NSScreen.screens {
            if let screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, screenID == displayID {
                let name = screen.localizedName
                displayNamesCache[displayID] = name
                return name
            }
        }
        if let cachedName = displayNamesCache[displayID] {
            return cachedName
        }
        return "外接显示器 (ID: \(displayID))"
    }
    
    // Build stylized resolution title using NSAttributedString
    private func buildResolutionTitle(width: Int, height: Int, isHiDPI: Bool, refreshRate: Double) -> NSAttributedString {
        let mainAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.labelColor
        ]
        
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        
        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
            .foregroundColor: NSColor.systemBlue
        ]
        
        let result = NSMutableAttributedString(string: "    \(width) × \(height)", attributes: mainAttrs)
        
        if refreshRate > 0 {
            result.append(NSAttributedString(string: "  \(Int(refreshRate))Hz", attributes: subAttrs))
        }
        
        if isHiDPI {
            result.append(NSAttributedString(string: "  HiDPI", attributes: badgeAttrs))
        } else {
            result.append(NSAttributedString(string: "  1x", attributes: subAttrs))
        }
        
        return result
    }
    
    // Dynamically build/refresh the menu in-place
    func updateMenu() {
        guard let menu = self.statusItem.menu else { return }
        menu.removeAllItems() // Update in-place to prevent menu dismissal
        
        // App title and version
        let titleItem = NSMenuItem(title: "MacDisplay 屏幕管理器 v2.12", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Fetch all online displays
        let (builtin, external) = DisplayManager.shared.getDisplays()
        var allDisplays: [CGDirectDisplayID] = []
        if let b = builtin {
            allDisplays.append(b)
        }
        allDisplays.append(contentsOf: external)
        
        // Loop over each display to add configuration sections
        for displayID in allDisplays {
            let name = getDisplayName(for: displayID)
            let isBuiltin = CGDisplayIsBuiltin(displayID) != 0
            let isDisabled = DisplayManager.shared.isDisplayDisabled(displayID: displayID)
            let collapsed = isCollapsed[displayID] ?? false
            let filters = activeFilters[displayID] ?? [.all]
            let displayCollapsed = isDisplayCollapsed[displayID] ?? false
            
            // 1. Display Header & Toggle Switch item
            let headerItem = NSMenuItem()
            let headerView = DisplayHeaderView(
                displayID: displayID,
                name: (displayCollapsed ? "▶ " : "▼ ") + name,
                isBuiltin: isBuiltin,
                isDisabled: isDisabled
            )
            headerItem.view = headerView
            menu.addItem(headerItem)
            
            // Only add the rest of the display controls if the display is NOT collapsed
            if !displayCollapsed {
                // 2. Brightness Slider View
                if let currentBrightness = DisplayManager.shared.getBrightness(for: displayID) {
                    let sliderItem = NSMenuItem()
                    let sliderView = BrightnessSliderView(displayID: displayID, initialValue: currentBrightness)
                    sliderItem.view = sliderView
                    if isDisabled {
                        sliderView.slider.isEnabled = false
                        sliderView.slider.doubleValue = 0.0
                        sliderView.percentLabel.stringValue = "0%"
                    }
                    menu.addItem(sliderItem)
                } else {
                    let noBrightnessItem = NSMenuItem(title: "    亮度调节：此显示器不支持", action: nil, keyEquivalent: "")
                    noBrightnessItem.isEnabled = false
                    noBrightnessItem.attributedTitle = NSAttributedString(string: "    亮度调节：此显示器不支持", attributes: [
                        .font: NSFont.systemFont(ofSize: 11),
                        .foregroundColor: NSColor.secondaryLabelColor
                    ])
                    menu.addItem(noBrightnessItem)
                }
                
                // 3. Resolutions Header (Collapsible toggle custom view)
                let collapseItem = NSMenuItem()
                let collapseView = CollapseHeaderView(
                    displayID: displayID,
                    isCollapsed: collapsed,
                    isDisabled: isDisabled
                )
                collapseItem.view = collapseView
                menu.addItem(collapseItem)
                
                // Show filter and resolution items if not collapsed and not disabled
                if !collapsed && !isDisabled {
                    // 3.1. Resolution Filter Bar View
                    let filterItem = NSMenuItem()
                    let filterView = ResolutionFilterView(displayID: displayID, activeFilters: filters)
                    filterItem.view = filterView
                    menu.addItem(filterItem)
                    
                    // 3.2. Resolutions Scroll List View
                    let filteredModes = DisplayManager.shared.getFilteredModes(for: displayID, filters: filters)
                    if let currentMode = CGDisplayCopyDisplayMode(displayID) {
                        let scrollItem = NSMenuItem()
                        let scrollView = ResolutionScrollAreaView(displayID: displayID, modes: filteredModes, currentMode: currentMode)
                        scrollItem.view = scrollView
                        menu.addItem(scrollItem)
                    }
                }
            }
            
            menu.addItem(NSMenuItem.separator())
        }
        
        // Auto-disable preference item
        let autoDisableItem = NSMenuItem(title: "连接外接显示器时自动关闭内建屏幕", action: #selector(toggleAutoDisable), keyEquivalent: "a")
        autoDisableItem.target = self
        autoDisableItem.state = autoDisableWhenConnected ? .on : .off
        autoDisableItem.isEnabled = (builtin != nil)
        menu.addItem(autoDisableItem)
        
        // Launch at login preference item
        let launchAtLoginItem = NSMenuItem(title: "开机自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.state = isLaunchAgentEnabled ? .on : .off
        menu.addItem(launchAtLoginItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Tip/Info
        let tipItem = NSMenuItem(title: "提示：保持笔记本开盖以使用 Touch ID 和散热", action: nil, keyEquivalent: "")
        tipItem.isEnabled = false
        tipItem.attributedTitle = NSAttributedString(string: "提示：保持笔记本开盖以使用 Touch ID 和散热", attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
        menu.addItem(tipItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Quit item
        let quitItem = NSMenuItem(title: "退出 MacDisplay", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }
    
    @objc func toggleAutoDisable() {
        autoDisableWhenConnected = !autoDisableWhenConnected
        
        let (builtin, external) = DisplayManager.shared.getDisplays()
        if autoDisableWhenConnected {
            if !external.isEmpty {
                if let b = builtin, !DisplayManager.shared.isDisplayDisabled(displayID: b) {
                    _ = DisplayManager.shared.disableDisplay(b)
                }
            }
        } else {
            if let b = builtin, DisplayManager.shared.isDisplayDisabled(displayID: b) {
                _ = DisplayManager.shared.enableDisplay(b)
            }
        }
        updateMenu()
    }
    
    // MARK: - Launch at Login Helpers
    
    private var launchAgentURL: URL {
        let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return libraryDir.appendingPathComponent("LaunchAgents/com.zengjianchi.MacDisplay.plist")
    }
    
    private var isLaunchAgentEnabled: Bool {
        return FileManager.default.fileExists(atPath: launchAgentURL.path)
    }
    
    private func setLaunchAgentEnabled(_ enabled: Bool) {
        let url = launchAgentURL
        let fileManager = FileManager.default
        
        if enabled {
            let appPath = Bundle.main.bundlePath
            let plistContent = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.zengjianchi.MacDisplay</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(appPath)/Contents/MacOS/MacDisplay</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>ProcessType</key>
                <string>Interactive</string>
            </dict>
            </plist>
            """
            
            // Ensure LaunchAgents directory exists
            let launchAgentsDir = url.deletingLastPathComponent()
            try? fileManager.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true, attributes: nil)
            
            try? plistContent.write(to: url, atomically: true, encoding: .utf8)
        } else {
            try? fileManager.removeItem(at: url)
        }
    }
    
    @objc func toggleLaunchAtLogin() {
        setLaunchAgentEnabled(!isLaunchAgentEnabled)
        updateMenu()
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }
    
    // Called when display layout changes
    func handleDisplayReconfiguration() {
        let (builtin, external) = DisplayManager.shared.getDisplays()
        print("Display Reconfiguration. Built-in: \(String(describing: builtin)), External count: \(external.count), Previous external count: \(lastExternalCount)")
        
        if external.isEmpty {
            if let b = builtin, DisplayManager.shared.isDisplayDisabled(displayID: b) {
                print("No external displays connected. Auto-enabling built-in display...")
                _ = DisplayManager.shared.enableDisplay(b)
            }
        } else {
            if external.count > lastExternalCount {
                if autoDisableWhenConnected {
                    if let b = builtin, !DisplayManager.shared.isDisplayDisabled(displayID: b) {
                        print("New external display detected. Auto-disabling built-in display...")
                        _ = DisplayManager.shared.disableDisplay(b)
                    }
                }
            }
        }
        
        lastExternalCount = external.count
        updateMenu()
    }
}

// C-compatible callback for display events
func displayReconfigCallback(displayID: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags, userInfo: UnsafeMutableRawPointer?) {
    if !flags.contains(.beginConfigurationFlag) {
        DispatchQueue.main.async {
            AppDelegate.shared?.handleDisplayReconfiguration()
        }
    }
}
