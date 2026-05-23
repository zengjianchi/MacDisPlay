import Foundation
import CoreGraphics

enum ResolutionFilter: String {
    case all = "全部"
    case hidpi = "HiDPI"
    case hz60 = "60Hz"
    case hz120 = "120Hz"
    case hz144 = "144Hz"
    case hz200Plus = "200Hz+"
}

class DisplayManager {
    static let shared = DisplayManager()
    
    private var setBrightnessFunc: ((CGDirectDisplayID, Float) -> Int32)?
    private var getBrightnessFunc: ((CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32)?
    
    private var pendingBrightnessTasks: [CGDirectDisplayID: [DispatchWorkItem]] = [:]
    
    func cancelPendingBrightnessTasks(for displayID: CGDirectDisplayID) {
        if let tasks = pendingBrightnessTasks[displayID] {
            for task in tasks {
                task.cancel()
            }
        }
        pendingBrightnessTasks[displayID] = []
    }
    
    private func scheduleBrightnessTask(for displayID: CGDirectDisplayID, level: Float, delay: TimeInterval) {
        let task = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            _ = self.setBrightness(for: displayID, level: level)
        }
        pendingBrightnessTasks[displayID, default: []].append(task)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }
    
    private init() {
        // Dynamically load DisplayServices private framework
        let frameworkPath = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        if let handle = dlopen(frameworkPath, RTLD_NOW) {
            typealias SetBrightnessType = @convention(c) (CGDirectDisplayID, Float) -> Int32
            typealias GetBrightnessType = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
            
            if let setSym = dlsym(handle, "DisplayServicesSetBrightness") {
                self.setBrightnessFunc = unsafeBitCast(setSym, to: SetBrightnessType.self)
            }
            if let getSym = dlsym(handle, "DisplayServicesGetBrightness") {
                self.getBrightnessFunc = unsafeBitCast(getSym, to: GetBrightnessType.self)
            }
        } else {
            print("Warning: DisplayServices private framework could not be loaded dynamically.")
        }
    }
    
    /// Check if a display is Apple-branded or LG UltraFine which natively support macOS display services.
    private func isAppleOrSupportedHardwareDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        let vendorID = CGDisplayVendorNumber(displayID)
        // 1452 is Apple (0x05AC), 7789 is LG (0x1E6D), 1086 is LG (0x043E)
        return vendorID == 1452 || vendorID == 7789 || vendorID == 1086
    }
    
    /// Get the current display configuration: the built-in display ID (if any) and a list of active external display IDs.
    func getDisplays() -> (builtin: CGDirectDisplayID?, external: [CGDirectDisplayID]) {
        let maxDisplays: UInt32 = 16
        var onlineDisplays = [CGDirectDisplayID](repeating: 0, count: Int(maxDisplays))
        var displayCount: UInt32 = 0
        let err = CGGetOnlineDisplayList(maxDisplays, &onlineDisplays, &displayCount)
        
        guard err == .success else {
            return (nil, [])
        }
        
        var builtin: CGDirectDisplayID? = nil
        var external: [CGDirectDisplayID] = []
        
        for i in 0..<Int(displayCount) {
            let displayID = onlineDisplays[i]
            if CGDisplayIsBuiltin(displayID) != 0 {
                builtin = displayID
            } else {
                external.append(displayID)
            }
        }
        return (builtin, external)
    }
    
    /// Get brightness of a display.
    func getBrightness(for displayID: CGDirectDisplayID) -> Float? {
        if CGDisplayIsBuiltin(displayID) != 0 {
            if let getBrightness = getBrightnessFunc {
                var level: Float = 0.0
                let res = getBrightness(displayID, &level)
                if res == 0 {
                    return level
                }
            }
        }
        
        let savedKey = "brightness_\(displayID)"
        if UserDefaults.standard.object(forKey: savedKey) != nil {
            return UserDefaults.standard.float(forKey: savedKey)
        }
        
        if CGDisplayIsBuiltin(displayID) != 0 {
            return nil
        } else {
            // For external displays, first try hardware control via DisplayServices if it's Apple/LG
            if isAppleOrSupportedHardwareDisplay(displayID), let getBrightness = getBrightnessFunc {
                var level: Float = 0.0
                let res = getBrightness(displayID, &level)
                if res == 0 {
                    UserDefaults.standard.set(level, forKey: savedKey)
                    return level
                }
            }
            // Fallback to software brightness
            let savedSoftKey = "software_brightness_\(displayID)"
            if UserDefaults.standard.object(forKey: savedSoftKey) != nil {
                let val = UserDefaults.standard.float(forKey: savedSoftKey)
                UserDefaults.standard.set(val, forKey: savedKey)
                return val
            }
            return 1.0 // Default to 100%
        }
    }
    
    /// Set brightness of a display.
    func setBrightness(for displayID: CGDirectDisplayID, level: Float) -> Bool {
        if level > 0.05 {
            UserDefaults.standard.set(level, forKey: "brightness_\(displayID)")
        }
        
        if CGDisplayIsBuiltin(displayID) != 0 {
            guard let setBrightness = setBrightnessFunc else { return false }
            let res = setBrightness(displayID, level)
            return res == 0
        } else {
            // For external displays, first try hardware control if it's Apple/LG
            var hardwareSuccess = false
            if isAppleOrSupportedHardwareDisplay(displayID), let setBrightness = setBrightnessFunc {
                let res = setBrightness(displayID, level)
                hardwareSuccess = (res == 0)
            }
            
            if hardwareSuccess {
                return true
            }
            
            // Fallback to software brightness (gamma table)
            let savedKey = "software_brightness_\(displayID)"
            UserDefaults.standard.set(level, forKey: savedKey)
            return setSoftwareBrightness(for: displayID, level: level)
        }
    }
    
    /// Set software brightness via gamma table manipulation
    private func setSoftwareBrightness(for displayID: CGDirectDisplayID, level: Float) -> Bool {
        let tableSize: UInt32 = 256
        var redTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var greenTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var blueTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        
        for i in 0..<Int(tableSize) {
            let val = CGGammaValue(i) / CGGammaValue(tableSize - 1) * CGGammaValue(level)
            redTable[i] = val
            greenTable[i] = val
            blueTable[i] = val
        }
        
        let err = CGSetDisplayTransferByTable(displayID, tableSize, &redTable, &greenTable, &blueTable)
        return err == .success
    }
    
    /// Restore gamma table to normal (1.0 brightness)
    func restoreSoftwareGamma(for displayID: CGDirectDisplayID) -> Bool {
        let tableSize: UInt32 = 256
        var redTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var greenTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var blueTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        
        for i in 0..<Int(tableSize) {
            let val = CGGammaValue(i) / CGGammaValue(tableSize - 1)
            redTable[i] = val
            greenTable[i] = val
            blueTable[i] = val
        }
        
        let err = CGSetDisplayTransferByTable(displayID, tableSize, &redTable, &greenTable, &blueTable)
        return err == .success
    }
    
    /// Check if a specific display is currently disabled (i.e. mirrored and brightness is 0).
    func isDisplayDisabled(displayID: CGDirectDisplayID) -> Bool {
        let master = CGDisplayMirrorsDisplay(displayID)
        if master != 0 {
            // If it is the built-in display and mirrored, check if brightness is 0 or low
            if CGDisplayIsBuiltin(displayID) != 0 {
                if let brightness = getBrightness(for: displayID) {
                    return brightness < 0.05
                }
            }
            return true
        }
        return false
    }
    
    /// Toggle the display state between enabled and disabled.
    func toggleDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        if isDisplayDisabled(displayID: displayID) {
            return enableDisplay(displayID)
        } else {
            return disableDisplay(displayID)
        }
    }
    
    /// Disable a display by mirroring it to another display and setting its brightness to 0.
    func disableDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        let (builtin, external) = getDisplays()
        
        // Find a master display to mirror to
        var masterDisplay: CGDirectDisplayID? = nil
        if CGDisplayIsBuiltin(displayID) != 0 {
            // Built-in display: mirror to first external
            masterDisplay = external.first(where: { !isDisplayDisabled(displayID: $0) })
        } else {
            // External display: mirror to built-in or another external
            if let b = builtin, !isDisplayDisabled(displayID: b) {
                masterDisplay = b
            } else {
                masterDisplay = external.first(where: { $0 != displayID && !isDisplayDisabled(displayID: $0) })
            }
        }
        
        guard let master = masterDisplay else {
            print("disableDisplay: No other active display found to mirror to.")
            return false
        }
        
        // Save current brightness before disabling
        if let currentBrightness = getBrightness(for: displayID) {
            if currentBrightness > 0.05 {
                UserDefaults.standard.set(currentBrightness, forKey: "brightness_\(displayID)")
                print("disableDisplay: Saved brightness for display \(displayID) as \(currentBrightness)")
            }
        }
        
        print("disableDisplay: Mirroring \(displayID) to \(master)...")
        guard configureMirror(display: displayID, master: master) else {
            return false
        }
        
        cancelPendingBrightnessTasks(for: displayID)
        print("disableDisplay: Setting brightness to 0.0...")
        let _ = setBrightness(for: displayID, level: 0.0)
        
        // Retry setting brightness after delay to ensure it takes effect
        scheduleBrightnessTask(for: displayID, level: 0.0, delay: 0.5)
        scheduleBrightnessTask(for: displayID, level: 0.0, delay: 1.2)
        
        return true
    }
    
    /// Enable a display by removing mirroring and restoring its brightness.
    func enableDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        print("enableDisplay: Removing mirroring from \(displayID)...")
        guard configureMirror(display: displayID, master: nil) else {
            return false
        }
        
        // Restore brightness
        var targetBrightness: Float = 0.8
        let savedKey = "brightness_\(displayID)"
        if UserDefaults.standard.object(forKey: savedKey) != nil {
            targetBrightness = UserDefaults.standard.float(forKey: savedKey)
        }
        
        cancelPendingBrightnessTasks(for: displayID)
        print("enableDisplay: Restoring brightness to \(targetBrightness)...")
        let _ = setBrightness(for: displayID, level: targetBrightness)
        
        // Retry restoring brightness after delay to ensure it takes effect
        scheduleBrightnessTask(for: displayID, level: targetBrightness, delay: 0.5)
        scheduleBrightnessTask(for: displayID, level: targetBrightness, delay: 1.2)
        
        return true
    }
    
    /// Helper to configure mirroring in a transaction.
    private func configureMirror(display: CGDirectDisplayID, master: CGDirectDisplayID?) -> Bool {
        var configRef: CGDisplayConfigRef?
        let beginError = CGBeginDisplayConfiguration(&configRef)
        guard beginError == .success, let config = configRef else {
            print("Failed to begin display configuration")
            return false
        }
        
        let targetMaster = master ?? CGDirectDisplayID(0) // 0 means unmirror
        let configError = CGConfigureDisplayMirrorOfDisplay(config, display, targetMaster)
        
        if configError != .success {
            print("Failed to configure mirroring: \(configError)")
            CGCancelDisplayConfiguration(config)
            return false
        }
        
        let completionError = CGCompleteDisplayConfiguration(config, .permanently)
        if completionError != .success {
            print("Failed to complete display configuration: \(completionError)")
            return false
        }
        return true
    }
    
    /// Get resolutions (modes) for a display based on the active filters.
    func getFilteredModes(for displayID: CGDirectDisplayID, filters: Set<ResolutionFilter>) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else {
            return []
        }
        
        var uniqueModes: [String: CGDisplayMode] = [:]
        for mode in modes {
            // Always keep the current resolution size so it can be shown checked
            let isCurrent = if let current = CGDisplayCopyDisplayMode(displayID) {
                mode.width == current.width && mode.height == current.height
            } else {
                false
            }
            
            // Filter out low resolutions (lower than 1280x720) to keep the list clean,
            // unless it is the currently active resolution size.
            if (mode.width >= 1280 && mode.height >= 720) || isCurrent {
                let isHiDPI = mode.pixelWidth > mode.width
                
                // Match all active filters in the set
                var matches = true
                
                // 1. HiDPI Filter Check
                if filters.contains(.hidpi) {
                    if !isHiDPI { matches = false }
                }
                
                // 2. Refresh Rate Filters Check (OR combination among refresh rates)
                let rateFilters = filters.filter { $0 == .hz60 || $0 == .hz120 || $0 == .hz144 || $0 == .hz200Plus }
                if !rateFilters.isEmpty {
                    var rateMatches = false
                    for rf in rateFilters {
                        switch rf {
                        case .hz60:
                            let rate = Int(mode.refreshRate)
                            if rate == 60 || rate == 59 || rate == 50 { rateMatches = true }
                        case .hz120:
                            let rate = Int(mode.refreshRate)
                            if rate == 120 || rate == 119 { rateMatches = true }
                        case .hz144:
                            let rate = Int(mode.refreshRate)
                            if rate == 144 || rate == 143 { rateMatches = true }
                        case .hz200Plus:
                            if mode.refreshRate >= 199.0 { rateMatches = true }
                        default:
                            break
                        }
                    }
                    if !rateMatches { matches = false }
                }
                
                if matches {
                    let key = "\(mode.width)x\(mode.height)_\(isHiDPI)"
                    if let existing = uniqueModes[key] {
                        // Keep the one with the highest refresh rate
                        if mode.refreshRate > existing.refreshRate {
                            uniqueModes[key] = mode
                        }
                    } else {
                        uniqueModes[key] = mode
                    }
                }
            }
        }
        
        // Sort: descending by width, height, then HiDPI (Retina first)
        return uniqueModes.values.sorted {
            if $0.width != $1.width {
                return $0.width > $1.width
            }
            if $0.height != $1.height {
                return $0.height > $1.height
            }
            return ($0.pixelWidth > $0.width) && !($1.pixelWidth > $1.width)
        }
    }
    
    /// Set display resolution mode.
    func setResolution(for displayID: CGDirectDisplayID, mode: CGDisplayMode) -> Bool {
        var configRef: CGDisplayConfigRef?
        let beginError = CGBeginDisplayConfiguration(&configRef)
        guard beginError == .success, let config = configRef else {
            return false
        }
        
        let configError = CGConfigureDisplayWithDisplayMode(config, displayID, mode, nil)
        if configError != .success {
            CGCancelDisplayConfiguration(config)
            return false
        }
        
        let completionError = CGCompleteDisplayConfiguration(config, .permanently)
        return completionError == .success
    }
    
    // MARK: - Legacy Compatibility Methods (for AppDelegate safety)
    
    var isCurrentlyDisabled: Bool {
        let (builtin, _) = getDisplays()
        if let b = builtin {
            return isDisplayDisabled(displayID: b)
        }
        return false
    }
    
    func disableBuiltinDisplay() -> Bool {
        let (builtin, _) = getDisplays()
        if let b = builtin {
            return disableDisplay(b)
        }
        return false
    }
    
    func enableBuiltinDisplay() -> Bool {
        let (builtin, _) = getDisplays()
        if let b = builtin {
            return enableDisplay(b)
        }
        return false
    }
}
