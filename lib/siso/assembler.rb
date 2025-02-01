# frozen_string_literal: true

require "set"

module Siso
  # Brainfuck with names. Hands out cells and remembers where the pointer is.
  #
  # Every unallocated cell holds zero. Binary operations consume the right
  # operand and return the left cell with the result.
  class Assembler
    attr_reader :code

    def initialize
      @code = +""
      @pointer = 0
      @allocated = Set.new
    end

    # Lowest free cell.
    def alloc
      cell = 0
      cell += 1 while @allocated.include?(cell)
      @allocated << cell
      cell
    end

    # The cell must already be zero.
    def free(cell)
      @allocated.delete?(cell) or raise ArgumentError, "cell #{cell} is not allocated"
    end

    def clear(cell)
      to(cell)
      emit("[-]")
    end

    def inc(cell, amount = 1)
      to(cell)
      emit("+" * amount)
    end

    def dec(cell, amount = 1)
      to(cell)
      emit("-" * amount)
    end

    def set(cell, value)
      clear(cell)
      inc(cell, value)
    end

    def while_nonzero(cell)
      to(cell)
      emit("[")
      yield
      to(cell)
      emit("]")
    end

    # Adds the source to every target and zeroes it.
    def move(source, *targets)
      while_nonzero(source) do
        dec(source)
        targets.each { |target| inc(target) }
      end
    end

    # Adds the source to the target and keeps it.
    def copy(source, target)
      scratch = alloc
      move(source, target, scratch)
      move(scratch, source)
      free(scratch)
    end

    def add(target, operand)
      move(operand, target)
      free(operand)
      target
    end

    def sub(target, operand)
      while_nonzero(operand) do
        dec(operand)
        dec(target)
      end
      free(operand)
      target
    end

    def mul(target, operand)
      remaining = alloc
      move(target, remaining)
      while_nonzero(remaining) do
        dec(remaining)
        copy(operand, target)
      end
      free(remaining)
      discard(operand)
      target
    end

    def discard(cell)
      clear(cell)
      free(cell)
    end

    def print_string(string)
      cell = alloc
      to(cell)
      current = 0
      string.each_byte do |byte|
        distance = byte - current
        emit(distance.positive? ? "+" * distance : "-" * -distance)
        emit(".")
        current = byte
      end
      clear(cell)
      free(cell)
    end

    # The raw byte, not a number. Consumes the cell.
    def print_byte(cell)
      to(cell)
      emit(".")
      discard(cell)
    end

    private

    def emit(code)
      @code << code
    end

    def to(cell)
      distance = cell - @pointer
      emit(distance.positive? ? ">" * distance : "<" * -distance)
      @pointer = cell
    end
  end
end
