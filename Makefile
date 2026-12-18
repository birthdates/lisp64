AS       := clang
ASFLAGS  := -arch arm64 -c
LDFLAGS  := -arch arm64
BUILD    := build
BIN      := $(BUILD)/lisp64

SRCS     := src/main.s src/core.s src/lexer.s src/parser.s src/eval.s src/print.s
OBJS     := $(patsubst src/%.s,$(BUILD)/%.o,$(SRCS))

.PHONY: all clean test demo

all: $(BIN)

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/%.o: src/%.s | $(BUILD)
	$(AS) $(ASFLAGS) -o $@ $<

$(BIN): $(OBJS)
	$(AS) $(LDFLAGS) -o $@ $(OBJS)

test: $(BIN)
	bash tests/run_tests.sh

demo: $(BIN)
	@echo "=== lisp64 Demo: Fibonacci ==="
	./$(BIN) examples/fibonacci.l64
	@echo "=== lisp64 Demo: Closures & Higher-Order Functions ==="
	./$(BIN) examples/closures.l64

clean:
	rm -rf $(BUILD)
