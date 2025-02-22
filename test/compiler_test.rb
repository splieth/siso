# frozen_string_literal: true

require "test_helper"

class CompilerTest < Minitest::Test
  def run_siso(source)
    Siso::Interpreter.run(Siso.compile(source))
  end

  def test_puts_prints_a_string_literal_with_a_newline
    source = 'puts "Hello, World!"'
    output = run_siso(source)
    assert_equal "Hello, World!\n", output
  end

  def test_print_adds_no_newline
    source = %(print "a"\nprint "b")
    output = run_siso(source)
    assert_equal "ab", output
  end

  def test_puts_does_not_double_a_trailing_newline
    source = 'puts "a\n"'
    output = run_siso(source)
    assert_equal "a\n", output
  end

  def test_puts_without_arguments_prints_an_empty_line
    source = "puts"
    output = run_siso(source)
    assert_equal "\n", output
  end

  def test_puts_with_an_empty_string_prints_an_empty_line
    source = 'puts ""'
    output = run_siso(source)
    assert_equal "\n", output
  end

  def test_print_without_arguments_prints_nothing
    source = "print"
    output = run_siso(source)
    assert_equal "", output
  end

  def test_string_escapes_are_resolved
    source = 'puts "a\tb"'
    output = run_siso(source)
    assert_equal "a\tb\n", output
  end

  def test_single_quoted_strings_keep_backslashes
    source = "puts 'a\\tb'"
    output = run_siso(source)
    assert_equal "a\\tb\n", output
  end

  def test_non_ascii_strings_are_printed_as_utf8_bytes
    source = 'puts "Grüße"'
    output = run_siso(source)
    assert_equal "Grüße\n".b, output
  end

  def test_parentheses_around_arguments_are_accepted
    source = 'puts("a")'
    output = run_siso(source)
    assert_equal "a\n", output
  end

  def test_puts_prints_an_integer_literal
    source = "puts 42"
    output = run_siso(source)
    assert_equal "42\n", output
  end

  def test_print_prints_an_integer_without_a_newline
    source = "print 0\nprint 255"
    output = run_siso(source)
    assert_equal "0255", output
  end

  def test_integer_literals_in_other_notations
    source = "puts 0x10\nputs 1_0"
    output = run_siso(source)
    assert_equal "16\n10\n", output
  end

  def test_a_variable_holds_its_value
    source = "x = 5\nputs x"
    output = run_siso(source)
    assert_equal "5\n", output
  end

  def test_a_variable_can_be_reassigned
    source = "x = 1\nx = 2\nputs x"
    output = run_siso(source)
    assert_equal "2\n", output
  end

  def test_assigning_a_variable_copies_its_value
    source = "x = 3\ny = x\nx = 4\nputs y\nputs x"
    output = run_siso(source)
    assert_equal "3\n4\n", output
  end

  def test_reading_a_variable_does_not_change_it
    source = "x = 7\nputs x + x\nputs x"
    output = run_siso(source)
    assert_equal "14\n7\n", output
  end

  def test_an_expression_statement_has_no_effect
    source = "x = 1\nx + 1\nputs x"
    output = run_siso(source)
    assert_equal "1\n", output
  end

  def test_arithmetic_operators
    source = <<~RUBY
      puts 2 + 3
      puts 10 - 3
      puts 6 * 7
      puts 17 / 5
      puts 17 % 5
    RUBY
    output = run_siso(source)
    assert_equal "5\n7\n42\n3\n2\n", output
  end

  def test_operator_precedence_and_parentheses
    source = "puts 2 + 3 * 4\nputs((2 + 3) * 4)"
    output = run_siso(source)
    assert_equal "14\n20\n", output
  end

  def test_arithmetic_on_variables
    source = "x = 200\ny = x / 3\nputs y\nputs x % y"
    output = run_siso(source)
    assert_equal "66\n2\n", output
  end

  def test_arithmetic_wraps_around_at_one_byte
    source = "puts 200 + 100\nputs 3 - 5\nputs 16 * 16"
    output = run_siso(source)
    assert_equal "44\n254\n0\n", output
  end

  def test_compound_assignment
    source = <<~RUBY
      x = 5
      x += 3
      puts x
      x -= 1
      puts x
      x *= 2
      puts x
      x /= 3
      puts x
      x %= 3
      puts x
    RUBY
    output = run_siso(source)
    assert_equal "8\n7\n14\n4\n1\n", output
  end

  def test_an_empty_program_prints_nothing
    source = "# nothing to see here\n"
    output = run_siso(source)
    assert_equal "", output
  end
end
