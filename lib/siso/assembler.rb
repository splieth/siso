# frozen_string_literal: true

require "set"

module Siso
  # Brainfuck macro assembler: hands out tape cells and tracks the pointer.
  #
  # Every unallocated cell holds zero. "Consuming" a cell zeroes and frees it.
  # Binary operations consume one operand and return the cell with the result.
  # Comparisons leave 1 or 0, arithmetic wraps at 256.
  class Assembler
    CANCELLING = { "+" => "-", "-" => "+", "<" => ">", ">" => "<" }.freeze

    def initialize
      @chunks = []
      @pointer = 0
      @allocated = Set.new
    end

    # The program so far, minus instruction pairs that cancel out.
    def code
      @chunks.join.each_char.with_object([]) do |command, kept|
        inverse = CANCELLING[command]
        inverse && inverse == kept.last ? kept.pop : kept << command
      end.join
    end

    # Lowest free cell.
    def alloc
      alloc_block(1)
    end

    # The cell must already be zero.
    def free(cell)
      @allocated.delete?(cell) or raise ArgumentError, "cell #{cell} is not allocated"
    end

    # A cell `branch` can test. Its two right neighbours are reserved as scratch.
    def alloc_branch_cell
      alloc_block(3)
    end

    def free_branch_cell(cell)
      3.times { |offset| free(cell + offset) }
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

    # Constant-time test that keeps the cell, which must come from
    # `alloc_branch_cell`. Between the bracket pairs the pointer position
    # depends on the data: first scratch cell if `nonzero` ran, tested cell if
    # not. Both paths meet on the second scratch cell.
    def branch(cell, nonzero:, zero:)
      flag = cell + 1
      inc(flag)
      to(cell)
      emit("[")
      nonzero.call
      to(flag)
      emit("-]>[")
      to(cell)
      zero.call
      to(flag)
      emit("-")
      to(flag + 1)
      emit("]")
    end

    # Consumes the condition. Assembles `nonzero` before `zero`.
    def if_else(condition, nonzero:, zero:)
      tested = alloc_branch_cell
      move(condition, tested)
      free(condition)
      branch(tested, nonzero: nonzero, zero: zero)
      clear(tested)
      free_branch_cell(tested)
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
      remaining = alloc_branch_cell
      move(right, remaining)
      free(right)

      # Count both down together. If the right runs out first, the left was
      # not smaller.
      while_nonzero(left) do
        dec(left)
        branch(remaining, nonzero: -> { dec(remaining) }, zero: -> { clear(left) })
      end
      while_nonzero(remaining) do
        clear(remaining)
        inc(left)
      end

      free_branch_cell(remaining)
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
      countdown = alloc_branch_cell
      copy(divisor, countdown)

      while_nonzero(dividend) do
        dec(dividend)
        inc(remainder)
        dec(countdown)
        branch(countdown, nonzero: -> {}, zero: lambda {
          inc(quotient)
          clear(remainder)
          copy(divisor, countdown)
        })
      end

      clear(countdown)
      free_branch_cell(countdown)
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
        up = (byte - current) % 256
        emit(up <= 128 ? "+" * up : "-" * (256 - up))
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
      @chunks << code
    end

    def to(cell)
      distance = cell - @pointer
      emit(distance.positive? ? ">" * distance : "<" * -distance)
      @pointer = cell
    end

    def alloc_block(size)
      start = 0
      start += 1 while (start...start + size).any? { |cell| @allocated.include?(cell) }
      @allocated.merge(start...start + size)
      start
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
