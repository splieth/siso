# frozen_string_literal: true

require "test_helper"

class AssemblerTest < Minitest::Test
  BOUNDARY_VALUES = [0, 1, 2, 3, 9, 10, 11, 15, 99, 100, 101, 127, 128, 200, 254, 255].freeze

  # Allocates one cell per value and sets it.
  def cells(asm, *values)
    values.map { |value| asm.alloc.tap { |cell| asm.set(cell, value) } }
  end

  def run_program(asm)
    Siso::Interpreter.execute(asm.code, max_steps: 5_000_000)
  end

  # The tape is cut off after the last visited cell, hence the default.
  def value(result, cell)
    result.tape.fetch(cell, 0)
  end

  def assert_clean_tape(result, except: [], message: nil)
    leftovers = result.tape.each_with_index.reject { |value, cell| value.zero? || except.include?(cell) }
    assert_empty leftovers, "#{message} expected a clean tape, got #{result.dump}"
  end

  # Runs a binary operation on two cells and returns [result, result cell].
  def binary(operation, left, right)
    asm = Siso::Assembler.new
    a, b = cells(asm, left, right)
    result_cell = asm.public_send(operation, a, b)
    [run_program(asm), result_cell]
  end

  def assert_binary_operation(operation, pairs)
    # When
    outcomes = pairs.map { |left, right| binary(operation, left, right) }

    # Then
    pairs.zip(outcomes).each do |(left, right), (result, cell)|
      label = "#{operation}(#{left}, #{right})"
      assert_equal yield(left, right), value(result, cell), label
      assert_clean_tape result, except: [cell], message: label
    end
  end

  def test_set_overwrites_a_cell
    # Given
    asm = Siso::Assembler.new
    cell, = cells(asm, 7)

    # When
    asm.set(cell, 200)
    result = run_program(asm)

    # Then
    assert_equal 200, value(result, cell)
  end

  def test_move_adds_the_source_to_every_target_and_zeroes_it
    # Given
    asm = Siso::Assembler.new
    a, b = cells(asm, 5, 3)
    c = asm.alloc

    # When
    asm.move(a, b, c)
    result = run_program(asm)

    # Then
    assert_equal [0, 8, 5], [a, b, c].map { |cell| value(result, cell) }
  end

  def test_copy_keeps_the_source
    # Given
    asm = Siso::Assembler.new
    a, = cells(asm, 42)
    b = asm.alloc

    # When
    asm.copy(a, b)
    result = run_program(asm)

    # Then
    assert_equal [42, 42], [a, b].map { |cell| value(result, cell) }
    assert_clean_tape result, except: [a, b]
  end

  def test_while_nonzero_repeats_until_the_cell_is_zero
    # Given
    asm = Siso::Assembler.new
    counter, = cells(asm, 3)

    # When
    asm.while_nonzero(counter) do
      asm.print_string("x")
      asm.dec(counter)
    end
    result = run_program(asm)

    # Then
    assert_equal "xxx", result.output
  end

  def test_branch_runs_the_nonzero_side_without_changing_the_cell
    # Given
    asm = Siso::Assembler.new
    cell = asm.alloc_branch_cell
    asm.set(cell, 3)

    # When
    asm.branch(cell, nonzero: -> { asm.print_string("N") }, zero: -> { asm.print_string("Z") })
    asm.print_string("!")
    result = run_program(asm)

    # Then
    assert_equal "N!", result.output
    assert_equal 3, value(result, cell)
    assert_clean_tape result, except: [cell]
  end

  def test_branch_runs_the_zero_side_for_a_zero_cell
    # Given
    asm = Siso::Assembler.new
    cell = asm.alloc_branch_cell

    # When
    asm.branch(cell, nonzero: -> { asm.print_string("N") }, zero: -> { asm.print_string("Z") })
    asm.print_string("!")
    result = run_program(asm)

    # Then
    assert_equal "Z!", result.output
    assert_clean_tape result
  end

  def test_if_else_picks_a_side_and_consumes_the_condition
    # Given
    expected = { 0 => "Z", 1 => "N", 200 => "N" }

    # When
    results = expected.keys.map do |input|
      asm = Siso::Assembler.new
      condition, = cells(asm, input)
      asm.if_else(condition, nonzero: -> { asm.print_string("N") }, zero: -> { asm.print_string("Z") })
      run_program(asm)
    end

    # Then
    assert_equal expected.values, results.map(&:output)
    results.each { |result| assert_clean_tape result }
  end

  def test_logical_not_turns_zero_into_one_and_everything_else_into_zero
    # Given
    expected = { 0 => 1, 1 => 0, 7 => 0, 255 => 0 }

    # When
    outcomes = expected.keys.map do |input|
      asm = Siso::Assembler.new
      cell, = cells(asm, input)
      asm.logical_not(cell)
      [run_program(asm), cell]
    end

    # Then
    assert_equal expected.values, outcomes.map { |result, cell| value(result, cell) }
    outcomes.each { |result, cell| assert_clean_tape result, except: [cell] }
  end

  {
    equal: :==, not_equal: :!=, less_than: :<, greater_than: :>,
    less_or_equal: :<=, greater_or_equal: :>=
  }.each do |operation, ruby_operator|
    define_method("test_#{operation}_matches_ruby") do
      # Given
      pairs = BOUNDARY_VALUES.product(BOUNDARY_VALUES)

      assert_binary_operation(operation, pairs) { |a, b| a.public_send(ruby_operator, b) ? 1 : 0 }
    end
  end

  def test_add_wraps_like_a_byte
    # Given
    pairs = BOUNDARY_VALUES.product(BOUNDARY_VALUES)

    assert_binary_operation(:add, pairs) { |a, b| (a + b) % 256 }
  end

  def test_sub_wraps_like_a_byte
    # Given
    pairs = BOUNDARY_VALUES.product(BOUNDARY_VALUES)

    assert_binary_operation(:sub, pairs) { |a, b| (a - b) % 256 }
  end

  def test_mul_wraps_like_a_byte
    # Given
    values = [0, 1, 2, 3, 10, 15, 16, 17, 100, 255]
    pairs = values.product(values)

    assert_binary_operation(:mul, pairs) { |a, b| (a * b) % 256 }
  end

  def test_divmod_matches_ruby_and_consumes_its_operands
    # Given
    pairs = BOUNDARY_VALUES.product(BOUNDARY_VALUES - [0])

    # When
    outcomes = pairs.map do |dividend, divisor|
      asm = Siso::Assembler.new
      a, b = cells(asm, dividend, divisor)
      quotient, remainder = asm.divmod(a, b)
      [run_program(asm), quotient, remainder]
    end

    # Then
    pairs.zip(outcomes).each do |(dividend, divisor), (result, quotient, remainder)|
      label = "#{dividend}.divmod(#{divisor})"
      assert_equal dividend.divmod(divisor), [value(result, quotient), value(result, remainder)], label
      assert_clean_tape result, except: [quotient, remainder], message: label
    end
  end

  def test_print_decimal_prints_every_byte_value_like_ruby
    # Given
    numbers = (0..255).to_a

    # When
    results = numbers.map do |number|
      asm = Siso::Assembler.new
      cell, = cells(asm, number)
      asm.print_decimal(cell)
      run_program(asm)
    end

    # Then
    assert_equal numbers.map(&:to_s), results.map(&:output)
    results.each { |result| assert_clean_tape result }
  end

  def test_print_string_writes_the_bytes_and_leaves_the_tape_clean
    # Given
    asm = Siso::Assembler.new

    # When
    asm.print_string("Hello, World!\n")
    result = run_program(asm)

    # Then
    assert_equal "Hello, World!\n", result.output
    assert_clean_tape result
  end

  def test_print_string_handles_non_ascii_bytes
    # Given
    asm = Siso::Assembler.new

    # When
    asm.print_string("Grüße")
    result = run_program(asm)

    # Then
    assert_equal "Grüße".b, result.output
  end

  def test_freed_cells_are_handed_out_again
    # Given
    asm = Siso::Assembler.new
    first = asm.alloc
    asm.alloc
    asm.free(first)

    # When
    reused = asm.alloc

    # Then
    assert_equal first, reused
  end

  def test_code_contains_no_instruction_pairs_that_cancel_out
    # Given
    asm = Siso::Assembler.new
    cell, = cells(asm, 123)
    asm.print_decimal(cell)

    # When
    code = asm.code

    # Then
    refute_match(/<>|><|\+-|-\+/, code)
  end
end
