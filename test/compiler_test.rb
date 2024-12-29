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

  def test_an_empty_program_prints_nothing
    source = "# nothing to see here\n"
    output = run_siso(source)
    assert_equal "", output
  end
end
