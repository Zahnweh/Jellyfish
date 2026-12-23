APP_NAME     := Jellyfish
APP_VERSION  := 2.5.7
BUILD_NUMBER := 21
BUNDLE_ID    := de.extragroup.jellyfish
# Ohne diese Angabe trägt Swift ab Xcode 27 macOS 13 als SDK ein.
SDK_VERSION  := $(shell xcrun --sdk macosx --show-sdk-version)
BUILD_FLAGS  := -c release -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker $(SDK_VERSION)
# Bundle außerhalb des (File-Provider-synchronisierten) Projektordners bauen,
# sonst scheitert codesign an com.apple.fileprovider-Attributen.
STAGE_DIR    := $(or $(TMPDIR),/tmp)/jellyfish-build
APP_BUNDLE   := $(STAGE_DIR)/$(APP_NAME).app
CONTENTS     := $(APP_BUNDLE)/Contents
DMG_NAME     := build/$(APP_NAME)-$(APP_VERSION).dmg
INSTALL_DIR  := /Applications
# Die alte App zuerst entfernen: Übrig gebliebene Dateien machen die Signatur ungültig.
COPY_APP      = rm -rf "$(INSTALL_DIR)/$(APP_NAME).app" && cp -R "$(APP_BUNDLE)" "$(INSTALL_DIR)/"

.PHONY: all release bundle dmg install test clean

all: release

# ── Build ──────────────────────────────────────────────────────────────────────
release:
	swift build $(BUILD_FLAGS)
	@$(MAKE) --no-print-directory bundle

# ── Bundle ─────────────────────────────────────────────────────────────────────
bundle:
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p build
	@mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"

	@# Der Ausgabeordner hängt von der Swift-Version ab, deshalb Swift selbst fragen.
	BIN=$$(swift build $(BUILD_FLAGS) --show-bin-path) && cp "$$BIN/$(APP_NAME)" "$(CONTENTS)/MacOS/$(APP_NAME)"

	xcrun actool Resources/AppIcon.icon --compile "$(CONTENTS)/Resources" \
		--platform macosx --minimum-deployment-target 26.0 --app-icon AppIcon \
		--output-partial-info-plist /dev/null >/dev/null
	cp "Sources/Jellyfish/StatusBarTemplate@2x.png" "$(CONTENTS)/Resources/"
	cp "Sources/Jellyfish/snippets.json" "$(CONTENTS)/Resources/"
	cp "Resources/Lucide-LICENSE.txt" "$(CONTENTS)/Resources/"

	@sed \
		-e 's/$$(APP_VERSION)/$(APP_VERSION)/g' \
		-e 's/$$(BUILD_NUMBER)/$(BUILD_NUMBER)/g' \
		"Resources/Info.plist" > "$(CONTENTS)/Info.plist"

	xattr -cr "$(APP_BUNDLE)"
	codesign --force --deep --sign "Jellyfish Local Signing" "$(APP_BUNDLE)" 2>/dev/null || \
		codesign --force --deep --sign - "$(APP_BUNDLE)"
	@echo "✅ $(APP_BUNDLE) fertig"

# ── DMG ────────────────────────────────────────────────────────────────────────
dmg: release
	@MOUNT=$$(mktemp -d) && \
	rm -f "$(DMG_NAME)" "build/$(APP_NAME)_rw.dmg" && \
	hdiutil create -size 100m -volname "$(APP_NAME)" -fs HFS+ -o "build/$(APP_NAME)_rw.dmg" && \
	hdiutil attach -readwrite -noverify -noautoopen -mountpoint "$$MOUNT" "build/$(APP_NAME)_rw.dmg" && \
	ditto "$(APP_BUNDLE)" "$$MOUNT/$(APP_NAME).app" && \
	ln -s /Applications "$$MOUNT/Applications" && \
	hdiutil detach "$$MOUNT" && \
	rmdir "$$MOUNT" && \
	hdiutil convert "build/$(APP_NAME)_rw.dmg" -format UDZO -o "$(DMG_NAME)" && \
	rm -f "build/$(APP_NAME)_rw.dmg"
	@echo "✅ $(DMG_NAME) erstellt"
	@pkill $(APP_NAME) 2>/dev/null || true
	$(COPY_APP)
	@echo "✅ $(INSTALL_DIR)/$(APP_NAME).app aktualisiert"

# ── Install ────────────────────────────────────────────────────────────────────
install: release
	@pkill $(APP_NAME) 2>/dev/null || true
	$(COPY_APP)
	open "$(INSTALL_DIR)/$(APP_NAME).app"
	@echo "✅ $(APP_NAME) installiert und gestartet"

# ── Test ───────────────────────────────────────────────────────────────────────
# Ohne Xcode (nur Command Line Tools) findet Swift das Testing-Framework nicht
# von allein, deshalb die Suchpfade.
CLT_DEV      := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS   := $(if $(findstring CommandLineTools,$(shell xcode-select -p)),\
	-Xswiftc -F -Xswiftc $(CLT_DEV)/Frameworks \
	-Xlinker -F -Xlinker $(CLT_DEV)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT_DEV)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT_DEV)/usr/lib)

test:
	swift test $(TEST_FLAGS)

# ── Clean ──────────────────────────────────────────────────────────────────────
clean:
	rm -rf .build build
