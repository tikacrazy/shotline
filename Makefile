APP_NAME     = Shotline
VERSION      = $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
BUILD_DIR    = build
APP_BUNDLE   = $(BUILD_DIR)/$(APP_NAME).app
DIST_DIR     = dist
DIST_ZIP     = $(DIST_DIR)/$(APP_NAME)-$(VERSION).zip
INSTALL_PATH = /Applications/$(APP_NAME).app

.PHONY: all build run stop install uninstall dist clean status version test help

all: build

build:
	@./build.sh

run: build stop
	@open "$(APP_BUNDLE)"

stop:
	@-pkill -x $(APP_NAME) || true

install: build stop
	@rm -rf "$(INSTALL_PATH)"
	@cp -R "$(APP_BUNDLE)" "$(INSTALL_PATH)"
	@echo "✅ Installed to $(INSTALL_PATH)"
	@open "$(INSTALL_PATH)"

uninstall: stop
	@rm -rf "$(INSTALL_PATH)"
	@echo "✅ Removed $(INSTALL_PATH)"

dist: build
	@mkdir -p $(DIST_DIR)
	@rm -f "$(DIST_ZIP)"
	@ditto -c -k --keepParent "$(APP_BUNDLE)" "$(DIST_ZIP)"
	@shasum -a 256 "$(DIST_ZIP)"
	@echo "✅ Packaged $(DIST_ZIP)"

clean:
	@rm -rf $(BUILD_DIR) $(DIST_DIR)

status:
	@pgrep -x $(APP_NAME) >/dev/null && echo "$(APP_NAME) is running." || echo "$(APP_NAME) is not running."

version:
	@echo $(VERSION)

test:
	@mkdir -p $(BUILD_DIR)
	@clang -fobjc-arc -O2 -Wall -mmacosx-version-min=14.0 \
		-framework Cocoa -framework Vision -framework CoreImage -framework CoreGraphics -framework ScreenCaptureKit -framework UniformTypeIdentifiers \
		-Isrc scripts/ocr_test.m src/TextRecognizer.m src/ScreenCapturer.m src/ImageExporter.m src/Annotations/SLAnnotation.m src/Prefs.m src/HotkeyManager.m \
		-framework Carbon -o $(BUILD_DIR)/ocr_test
	@$(BUILD_DIR)/ocr_test

help:
	@echo "make           Build $(APP_NAME).app into $(BUILD_DIR)/"
	@echo "make run       Build and launch"
	@echo "make install   Build and install to /Applications"
	@echo "make uninstall Remove from /Applications"
	@echo "make dist      Build a release zip in $(DIST_DIR)/"
	@echo "make test      Run unit tests"
	@echo "make stop      Quit the running app"
	@echo "make clean     Remove build output"
	@echo "make version   Print the current version"
