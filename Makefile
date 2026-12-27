.PHONY: build test run app install dmg clean

build:
	swift build -c release --arch arm64

test:
	swift test

run:
	swift run SwiftClip

app:
	chmod +x scripts/build-app.sh
	./scripts/build-app.sh

install: app
	-pkill -x SwiftClip 2>/dev/null || true
	sleep 0.3
	rm -rf "/Applications/SwiftClip.app"
	cp -R "dist/SwiftClip.app" "/Applications/SwiftClip.app"
	@echo "✅ Installed to /Applications/SwiftClip.app"

dmg:
	chmod +x scripts/build-app.sh
	CREATE_DMG=1 ./scripts/build-app.sh

clean:
	rm -rf .build dist
