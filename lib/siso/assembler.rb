# frozen_string_literal: true

require "set"

module Siso
  # Brainfuck with names. Hands out cells and remembers where the pointer is.
  #
  # Every unallocated cell holds zero. Binary operations consume the right
  # operand and return the left cell with the result. Comparisons leave 1 or
  # 0, arithmetic wraps at 256.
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

    # Consumes the condition. Assembles `nonzero` before `zero`.
    def if_else(condition, nonzero:, zero:)
      otherwise = alloc
      inc(otherwise)
      while_nonzero(condition) do
        clear(condition)
        dec(otherwise)
        nonzero.call
      end
      free(condition)
      while_nonzero(otherwise) do
        dec(otherwise)
        zero.call
      end
      free(otherwise)
    end

    # Zero becomes 1, everything else 0.
    def logical_not(cell)
      result = alloc
      inc(result)
      while_nonzero(cell) do
        clear(cell)
        dec(result)
      end
      move(result, cell)
      free(result)
      cell
    end

    def equal(left, right)
      logical_not(sub(left, right))
    end

    def not_equal(left, right)
      logical_not(equal(left, right))
    end

    def less_than(left, right)
      # Count both down together. If the right runs out first, the left was
      # not smaller.
      while_nonzero(left) do
        dec(left)
        probe = alloc
        copy(right, probe)
        if_else(probe, nonzero: -> { dec(right) }, zero: -> { clear(left) })
      end
      while_nonzero(right) do
        clear(right)
        inc(left)
      end

      free(right)
      left
    end

    def greater_than(left, right)
      less_than(right, left)
    end

    def less_or_equal(left, right)
      logical_not(greater_than(left, right))
    end

    def greater_or_equal(left, right)
      logical_not(less_than(left, right))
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

    # Returns [quotient, remainder] and consumes both operands. Dividing by
    # zero gives quotient 0 and the dividend as remainder. Ruby would raise.
    def divmod(dividend, divisor)
      quotient = alloc
      remainder = alloc
      countdown = alloc
      copy(divisor, countdown)

      while_nonzero(dividend) do
        dec(dividend)
        inc(remainder)
        dec(countdown)

        # Countdown hit zero: one more for the quotient, start over.
        hit = alloc
        inc(hit)
        probe = alloc
        copy(countdown, probe)
        while_nonzero(probe) do
          clear(probe)
          dec(hit)
        end
        free(probe)
        while_nonzero(hit) do
          dec(hit)
          inc(quotient)
          clear(remainder)
          copy(divisor, countdown)
        end
        free(hit)
      end

      clear(countdown)
      free(countdown)
      clear(divisor)
      free(divisor)
      free(dividend)
      [quotient, remainder]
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

    # No leading zeros. Consumes the cell.
    def print_decimal(cell)
      hundreds, rest = divmod(cell, constant(100))
      tens, ones = divmod(rest, constant(10))

      # Print the tens digit if it is nonzero or follows a hundreds digit.
      show_tens = alloc
      while_nonzero(hundreds) do
        inc(show_tens)
        print_digit(hundreds)
      end
      copy(tens, show_tens)
      while_nonzero(show_tens) do
        clear(show_tens)
        print_digit(tens)
      end
      print_digit(ones)

      [hundreds, tens, ones, show_tens].each { |digit| free(digit) }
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

    def constant(value)
      alloc.tap { |cell| inc(cell, value) }
    end

    # Expects 0..9. Zeroes the cell.
    def print_digit(cell)
      inc(cell, "0".ord)
      emit(".")
      clear(cell)
    end
  end
end
