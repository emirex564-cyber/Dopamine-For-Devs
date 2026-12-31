.PHONY: all bootstrap archives test clean

ARCHIVES_DIR ?= ./archives

all: bootstrap

bootstrap: build/bootstrap-decode

build/bootstrap-decode: Bootstrap/Source/decode.c
	@mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra $$(pkg-config --cflags libzstd) $< $(LDFLAGS) $$(pkg-config --libs libzstd) -o $@

archives: bootstrap
	sh Bootstrap/download.sh "$(ARCHIVES_DIR)"

test: bootstrap
	sh Tests/smoke.sh
	python3 -m unittest discover -s Tests -p 'test_*.py'

clean:
	rm -f build/bootstrap-decode
