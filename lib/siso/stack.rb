# frozen_string_literal: true

module Siso
  # Expressions on a stack at the right end of the tape instead of allocated
  # cells. Push, pop, done. In theory.
  class Stack
    def initialize(asm, base: 100)
      @asm = asm
      @base = base
      @depth = 0
    end

    def push(value)
      cell = @base + @depth
      @asm.set(cell, value)
      @depth += 1
      cell
    end

    def push_cell(source)
      cell = @base + @depth
      @asm.copy(source, cell)
      @depth += 1
      cell
    end

    def pop
      raise "stack underflow" if @depth.zero?

      @depth -= 1
      @base + @depth
    end

    # Pops two, pushes one. The pointer ends up somewhere. FIXME
    def binary(operation)
      right = pop
      left = pop
      @asm.public_send(operation, left, right)
      @depth += 1
      left
    end
  end
end
