# frozen_string_literal: true

require "test_helper"

class CompileErrorTest < Minitest::Test
  def compile_error(source)
    assert_raises(Siso::CompileError) { Siso.compile(source, path: "t.rb") }.message
  end

  # `cases` maps each source to the error it must produce.
  def assert_compile_errors(cases)
    # When
    messages = cases.keys.map { |source| compile_error(source) }

    # Then
    assert_equal cases.values, messages
  end

  def test_syntax_errors_are_reported_with_their_position
    # Given
    source = "puts 1 +"

    # When
    message = compile_error(source)

    # Then
    assert_match(/\At\.rb:1:9: error: syntax error: unexpected end-of-input/, message)
  end

  def test_arrays_are_rejected
    # Given
    source = %(puts "a"\n[1, 2, 3])

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:2:1: error: arrays are not supported", message
  end

  def test_method_definitions_are_rejected
    # Given
    source = "def foo; end"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: method definitions are not supported", message
  end

  def test_classes_are_rejected
    # Given
    source = "class Foo; end"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: classes are not supported", message
  end

  def test_unknown_method_calls_are_rejected
    # Given
    source = "gets"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: calls to 'gets' are not supported", message
  end

  def test_method_calls_on_receivers_are_rejected
    # Given
    source = 'puts "a".upcase'

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:10: error: calls to 'upcase' are not supported", message
  end

  def test_blocks_are_rejected
    # Given
    source = "3.times { puts }"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:3: error: calls to 'times' are not supported", message
  end

  def test_puts_with_several_arguments_is_rejected
    # Given
    source = 'puts "a", "b"'

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: puts takes at most one argument", message
  end

  def test_string_interpolation_is_rejected
    # Given
    source = 'puts "a#{1}"'

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:6: error: string interpolation is not supported", message
  end

  def test_strings_outside_of_puts_and_print_are_rejected
    # Given
    source = '"just a string"'

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: strings are only supported as a literal argument to puts or print", message
  end

  def test_integer_literals_above_255_are_rejected
    # Given
    source = "puts 256"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:6: error: integer literal 256 is out of range (0..255)", message
  end

  def test_negative_integer_literals_are_rejected
    # Given
    source = "x = -1"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:5: error: negative integers are not supported", message
  end

  def test_unary_minus_is_rejected
    # Given
    source = "x = 1\nputs -x"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:2:6: error: unary minus is not supported", message
  end

  def test_unknown_operators_are_rejected
    # Given
    source = "puts 2 ** 3"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:8: error: operator '**' is not supported", message
  end

  def test_unknown_compound_operators_are_rejected
    # Given
    source = "x = 1\nx <<= 2"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:2:3: error: operator '<<' is not supported", message
  end

  def test_or_assignment_is_rejected
    # Given
    source = "x ||= 1"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: ||= is not supported", message
  end

  def test_division_by_a_literal_zero_is_rejected
    # Given
    cases = {
      "puts 5 / 0" => "t.rb:1:10: error: division by zero",
      "puts 5 % 0" => "t.rb:1:10: error: division by zero",
      "x = 5\nx /= 0" => "t.rb:2:6: error: division by zero"
    }

    assert_compile_errors(cases)
  end

  def test_undefined_names_are_rejected
    # Given
    source = "puts y"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:6: error: undefined local variable or method 'y'", message
  end

  def test_compound_assignment_needs_an_assigned_variable
    # Given
    source = "x += 1"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: variable 'x' might not have been assigned here (siso has no nil)", message
  end

  def test_assignment_inside_an_expression_is_rejected
    # Given
    cases = {
      "puts(x = 1)" => "t.rb:1:6: error: assignment is only supported as a statement",
      "x = y = 1" => "t.rb:1:5: error: assignment is only supported as a statement"
    }

    assert_compile_errors(cases)
  end

  def test_puts_as_a_value_is_rejected
    # Given
    source = 'x = puts "a"'

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:5: error: puts is only supported as a statement", message
  end

  def test_conditions_must_be_boolean
    # Given
    cases = {
      "if 1\nend" => "t.rb:1:4: error: condition must be a Boolean, got Integer",
      "unless 0\nend" => "t.rb:1:8: error: condition must be a Boolean, got Integer",
      "while 1\nend" => "t.rb:1:7: error: condition must be a Boolean, got Integer",
      "until 1\nend" => "t.rb:1:7: error: condition must be a Boolean, got Integer",
      'puts "a" if 1' => "t.rb:1:13: error: condition must be a Boolean, got Integer"
    }

    assert_compile_errors(cases)
  end

  def test_a_variable_cannot_change_its_type
    # Given
    cases = {
      "x = 1\nx = true" => "t.rb:2:1: error: variable 'x' is an Integer and cannot be assigned a Boolean",
      "x = 1 == 1\nx = 5" => "t.rb:2:1: error: variable 'x' is a Boolean and cannot be assigned an Integer"
    }

    assert_compile_errors(cases)
  end

  def test_puts_cannot_print_a_boolean
    # Given
    cases = {
      "puts true" => "t.rb:1:6: error: puts cannot print a Boolean",
      "print 1 < 2" => "t.rb:1:7: error: print cannot print a Boolean"
    }

    assert_compile_errors(cases)
  end

  def test_arithmetic_requires_integers
    # Given
    cases = {
      "puts 1 + true" => "t.rb:1:10: error: operator '+' requires Integer operands, got Boolean",
      "puts false * 2" => "t.rb:1:6: error: operator '*' requires Integer operands, got Boolean",
      "b = true\nb += 1" => "t.rb:2:1: error: operator '+' requires Integer operands, got Boolean"
    }

    assert_compile_errors(cases)
  end

  def test_ordering_comparisons_require_integers
    # Given
    source = "if true < false\nend"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:4: error: operator '<' requires Integer operands, got Boolean", message
  end

  def test_equality_requires_matching_types
    # Given
    cases = {
      "if 1 == true\nend" => "t.rb:1:6: error: cannot compare Integer with Boolean",
      "if true != 1\nend" => "t.rb:1:9: error: cannot compare Boolean with Integer"
    }

    assert_compile_errors(cases)
  end

  def test_logical_operators_require_booleans
    # Given
    cases = {
      "if 1 && true\nend" => "t.rb:1:4: error: operator '&&' requires Boolean operands, got Integer",
      "if true || 2\nend" => "t.rb:1:12: error: operator '||' requires Boolean operands, got Integer",
      "if !5\nend" => "t.rb:1:5: error: operator '!' requires a Boolean operand, got Integer"
    }

    assert_compile_errors(cases)
  end

  def test_a_variable_assigned_in_only_one_branch_cannot_be_read_afterwards
    # Given
    unassigned = "variable 'x' might not have been assigned here (siso has no nil)"
    cases = {
      "if 1 == 1\n  x = 1\nend\nputs x" => "t.rb:4:6: error: #{unassigned}",
      "if 1 == 1\n  x = 1\nelse\n  y = 2\nend\nputs x" => "t.rb:6:6: error: #{unassigned}"
    }

    assert_compile_errors(cases)
  end

  def test_a_variable_assigned_only_inside_a_loop_cannot_be_read_afterwards
    # Given
    source = "while 1 == 2\n  x = 1\nend\nputs x"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:4:6: error: variable 'x' might not have been assigned here (siso has no nil)", message
  end

  def test_a_variable_assigned_in_one_branch_cannot_be_read_in_the_other
    # Given
    source = "if 1 == 1\n  x = 1\nelse\n  puts x\nend"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:4:8: error: variable 'x' might not have been assigned here (siso has no nil)", message
  end

  def test_if_as_a_value_is_rejected
    # Given
    cases = {
      "x = if true then 1 else 2 end" => "t.rb:1:5: error: if is only supported as a statement",
      "x = true ? 1 : 2" => "t.rb:1:5: error: the ternary operator is only supported as a statement",
      "x = unless true then 1 end" => "t.rb:1:5: error: unless is only supported as a statement"
    }

    assert_compile_errors(cases)
  end

  def test_loops_as_values_are_rejected
    # Given
    source = "x = while false do end"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:5: error: while is only supported as a statement", message
  end

  def test_begin_end_while_is_rejected
    # Given
    source = "begin\nend while false"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: begin/end loops are not supported", message
  end

  def test_break_and_next_are_rejected
    # Given
    cases = {
      "while true\n  break\nend" => "t.rb:2:3: error: break is not supported",
      "while true\n  next\nend" => "t.rb:2:3: error: next is not supported"
    }

    assert_compile_errors(cases)
  end

  def test_case_is_rejected
    # Given
    source = "case 1\nwhen 1 then puts\nend"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: case is not supported", message
  end

  def test_constructs_without_a_friendly_name_are_still_rejected
    # Given
    source = "alias a b"

    # When
    message = compile_error(source)

    # Then
    assert_equal "t.rb:1:1: error: this Ruby construct is not supported (AliasMethodNode)", message
  end
end
