.PHONY: build test app run clean universal

build:
	swift build

test:
	swift test

app:
	./Scripts/build-app.sh release

universal:
	UNIVERSAL=1 ./Scripts/build-app.sh release

run: app
	open build/ExposeKit.app

clean:
	swift package clean
	rm -rf build
