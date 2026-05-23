APP_NAME=MacDisplay
APP_BUNDLE=$(APP_NAME).app
MACOS_DIR=$(APP_BUNDLE)/Contents/MacOS
RESOURCES_DIR=$(APP_BUNDLE)/Contents/Resources

SWIFT_SOURCES=main.swift AppDelegate.swift DisplayManager.swift
FRAMEWORKS=-framework Cocoa -framework CoreGraphics -framework IOKit

all: $(APP_BUNDLE)

$(APP_BUNDLE): $(SWIFT_SOURCES) Info.plist AppIcon.icns
	@echo "Creating app bundle directories..."
	mkdir -p $(MACOS_DIR)
	mkdir -p $(RESOURCES_DIR)
	
	@echo "Compiling Swift files..."
	swiftc -O -o $(MACOS_DIR)/$(APP_NAME) $(SWIFT_SOURCES) $(FRAMEWORKS)
	
	@echo "Copying Info.plist..."
	cp Info.plist $(APP_BUNDLE)/Contents/Info.plist
	
	@echo "Copying AppIcon.icns..."
	cp AppIcon.icns $(RESOURCES_DIR)/AppIcon.icns
	
	@echo "Touching app bundle..."
	touch $(APP_BUNDLE)
	
	@echo "Build successful! Created $(APP_BUNDLE)"

clean:
	rm -rf $(APP_BUNDLE)
	@echo "Clean completed."
