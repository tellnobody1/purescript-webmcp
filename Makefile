.PHONY: build test

build:
	bun "$$(command -v spago)" build --pedantic-packages

test: build
	bun -e '(await import("./output/Test.Main/index.js")).main()'
