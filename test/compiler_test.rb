# frozen_string_literal: true

require "test_helper"

class CompilerTest < Minitest::Test
  def run_siso(source)
    Siso::Interpreter.run(Siso.compile(source), max_steps: 5_000_000)
  end

  def test_puts_prints_a_string_literal_with_a_newline
    # Given
    source = 'puts "Hello, World!"'

    # When
    output = run_siso(source)

    # Then
    assert_equal "Hello, World!\n", output
  end

  def test_print_adds_no_newline
    # Given
    source = %(print "a"\nprint "b")

    # When
    output = run_siso(source)

    # Then
    assert_equal "ab", output
  end

  def test_puts_does_not_double_a_trailing_newline
    # Given
    source = 'puts "a\n"'

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\n", output
  end

  def test_puts_without_arguments_prints_an_empty_line
    # Given
    source = "puts"

    # When
    output = run_siso(source)

    # Then
    assert_equal "\n", output
  end

  def test_puts_with_an_empty_string_prints_an_empty_line
    # Given
    source = 'puts ""'

    # When
    output = run_siso(source)

    # Then
    assert_equal "\n", output
  end

  def test_print_without_arguments_prints_nothing
    # Given
    source = "print"

    # When
    output = run_siso(source)

    # Then
    assert_equal "", output
  end

  def test_string_escapes_are_resolved
    # Given
    source = 'puts "a\tb"'

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\tb\n", output
  end

  def test_single_quoted_strings_keep_backslashes
    # Given
    source = "puts 'a\\tb'"

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\\tb\n", output
  end

  def test_non_ascii_strings_are_printed_as_utf8_bytes
    # Given
    source = 'puts "Grüße"'

    # When
    output = run_siso(source)

    # Then
    assert_equal "Grüße\n".b, output
  end

  def test_parentheses_around_arguments_are_accepted
    # Given
    source = 'puts("a")'

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\n", output
  end

  def test_puts_prints_an_integer_literal
    # Given
    source = "puts 42"

    # When
    output = run_siso(source)

    # Then
    assert_equal "42\n", output
  end

  def test_print_prints_an_integer_without_a_newline
    # Given
    source = "print 0\nprint 255"

    # When
    output = run_siso(source)

    # Then
    assert_equal "0255", output
  end

  def test_integer_literals_in_other_notations
    # Given
    source = "puts 0x10\nputs 1_0"

    # When
    output = run_siso(source)

    # Then
    assert_equal "16\n10\n", output
  end

  def test_a_variable_holds_its_value
    # Given
    source = "x = 5\nputs x"

    # When
    output = run_siso(source)

    # Then
    assert_equal "5\n", output
  end

  def test_a_variable_can_be_reassigned
    # Given
    source = "x = 1\nx = 2\nputs x"

    # When
    output = run_siso(source)

    # Then
    assert_equal "2\n", output
  end

  def test_assigning_a_variable_copies_its_value
    # Given
    source = "x = 3\ny = x\nx = 4\nputs y\nputs x"

    # When
    output = run_siso(source)

    # Then
    assert_equal "3\n4\n", output
  end

  def test_reading_a_variable_does_not_change_it
    # Given
    source = "x = 7\nputs x + x\nputs x"

    # When
    output = run_siso(source)

    # Then
    assert_equal "14\n7\n", output
  end

  def test_an_expression_statement_has_no_effect
    # Given
    source = "x = 1\nx + 1\nputs x"

    # When
    output = run_siso(source)

    # Then
    assert_equal "1\n", output
  end

  def test_arithmetic_operators
    # Given
    source = <<~RUBY
      puts 2 + 3
      puts 10 - 3
      puts 6 * 7
      puts 17 / 5
      puts 17 % 5
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "5\n7\n42\n3\n2\n", output
  end

  def test_operator_precedence_and_parentheses
    # Given
    source = "puts 2 + 3 * 4\nputs((2 + 3) * 4)"

    # When
    output = run_siso(source)

    # Then
    assert_equal "14\n20\n", output
  end

  def test_arithmetic_on_variables
    # Given
    source = "x = 200\ny = x / 3\nputs y\nputs x % y"

    # When
    output = run_siso(source)

    # Then
    assert_equal "66\n2\n", output
  end

  def test_arithmetic_wraps_around_at_one_byte
    # Given
    source = "puts 200 + 100\nputs 3 - 5\nputs 16 * 16"

    # When
    output = run_siso(source)

    # Then
    assert_equal "44\n254\n0\n", output
  end

  def test_compound_assignment
    # Given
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

    # When
    output = run_siso(source)

    # Then
    assert_equal "8\n7\n14\n4\n1\n", output
  end

  def test_if_else_picks_the_matching_branch
    # Given
    source = <<~RUBY
      if true
        puts "yes"
      else
        puts "no"
      end
      if false
        puts "yes"
      else
        puts "no"
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "yes\nno\n", output
  end

  def test_if_without_else_can_be_skipped
    # Given
    source = %(if false\n  puts "inside"\nend\nputs "after")

    # When
    output = run_siso(source)

    # Then
    assert_equal "after\n", output
  end

  def test_elsif_chains
    # Given
    source = <<~RUBY
      x = %d
      if x == 1
        puts "one"
      elsif x == 2
        puts "two"
      elsif x == 3
        puts "three"
      else
        puts "many"
      end
    RUBY

    # When
    outputs = [1, 2, 3, 4].map { |x| run_siso(format(source, x)) }

    # Then
    assert_equal ["one\n", "two\n", "three\n", "many\n"], outputs
  end

  def test_nested_ifs
    # Given
    source = <<~RUBY
      x = 5
      if x > 1
        if x > 10
          puts "big"
        else
          puts "inner"
        end
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "inner\n", output
  end

  def test_unless_with_and_without_else
    # Given
    source = <<~RUBY
      unless false
        puts "a"
      end
      unless true
        puts "b"
      else
        puts "c"
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\nc\n", output
  end

  def test_modifier_if_and_unless
    # Given
    source = <<~RUBY
      x = 1
      puts "a" if x == 1
      puts "b" if x == 2
      puts "c" unless x == 1
      puts "d" unless x == 2
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\nd\n", output
  end

  def test_ternary_as_a_statement
    # Given
    source = '1 == 2 ? puts("a") : puts("b")'

    # When
    output = run_siso(source)

    # Then
    assert_equal "b\n", output
  end

  def test_comparison_operators_match_ruby
    # Given
    pairs = [[1, 2], [2, 2], [3, 2], [0, 255], [255, 0], [0, 0]]
    operators = %i[== != < > <= >=]
    sources = operators.map do |operator|
      pairs.map { |a, b| %(if #{a} #{operator} #{b} then print "T" else print "F" end\n) }.join
    end

    # When
    outputs = sources.map { |source| run_siso(source) }

    # Then
    expected = operators.map do |operator|
      pairs.map { |a, b| a.public_send(operator, b) ? "T" : "F" }.join
    end
    assert_equal operators.zip(expected), operators.zip(outputs)
  end

  def test_boolean_variables_and_equality
    # Given
    source = <<~RUBY
      done = false
      done = true
      puts "done" if done
      puts "same" if done == true
      puts "different" if done != true
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "done\nsame\n", output
  end

  def test_negation
    # Given
    source = <<~RUBY
      puts "a" if !(1 == 2)
      puts "b" if not false
      puts "c" if !true
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\nb\n", output
  end

  def test_and_or_truth_tables
    # Given
    values = [true, false]
    source = values.product(values).map do |a, b|
      %(print "A" if #{a} && #{b}\nprint "a" unless #{a} && #{b}\n) +
        %(print "O" if #{a} || #{b}\nprint "o" unless #{a} || #{b}\n)
    end.join

    # When
    output = run_siso(source)

    # Then
    assert_equal "AOaOaOao", output
  end

  def test_and_or_keywords
    # Given
    source = %(puts "a" if (true and true)\nputs "b" if (false or true))

    # When
    output = run_siso(source)

    # Then
    assert_equal "a\nb\n", output
  end

  def test_a_division_guarded_by_and_is_safe
    # Given
    source = <<~RUBY
      x = 0
      if x != 0 && 10 / x > 1
        puts "big"
      else
        puts "safe"
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "safe\n", output
  end

  def test_a_variable_assigned_in_both_branches_is_usable_afterwards
    # Given
    source = <<~RUBY
      if 1 > 2
        x = 1
      else
        x = 2
      end
      puts x
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "2\n", output
  end

  def test_while_counts
    # Given
    source = <<~RUBY
      i = 1
      while i <= 5
        puts i
        i += 1
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "1\n2\n3\n4\n5\n", output
  end

  def test_while_with_a_false_condition_never_runs
    # Given
    source = %(while false\n  puts "never"\nend\nputs "end")

    # When
    output = run_siso(source)

    # Then
    assert_equal "end\n", output
  end

  def test_until_counts_down
    # Given
    source = <<~RUBY
      i = 3
      until i == 0
        puts i
        i -= 1
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "3\n2\n1\n", output
  end

  def test_modifier_while_and_until
    # Given
    source = <<~RUBY
      i = 0
      i += 1 while i < 5
      puts i
      i -= 1 until i == 0
      puts i
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "5\n0\n", output
  end

  def test_nested_loops
    # Given
    source = <<~RUBY
      row = 1
      while row <= 3
        column = 1
        while column <= 3
          print row * column
          print " "
          column += 1
        end
        puts
        row += 1
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "1 2 3 \n2 4 6 \n3 6 9 \n", output
  end

  def test_a_variable_first_assigned_inside_a_loop_keeps_working_across_iterations
    # Given
    source = <<~RUBY
      i = 0
      while i < 3
        double = i * 2
        puts double
        i += 1
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "0\n2\n4\n", output
  end

  def test_loops_and_branches_combine
    # Given
    source = <<~RUBY
      i = 1
      while i <= 4
        if i % 2 == 0
          puts "even"
        else
          puts i
        end
        i += 1
      end
    RUBY

    # When
    output = run_siso(source)

    # Then
    assert_equal "1\neven\n3\neven\n", output
  end

  def test_an_empty_program_prints_nothing
    # Given
    source = "# nothing to see here\n"

    # When
    output = run_siso(source)

    # Then
    assert_equal "", output
  end

  def test_output_is_wrapped_at_80_columns
    # Given
    source = %(puts "#{"siso " * 40}")

    # When
    lines = Siso.compile(source).lines

    # Then
    assert_operator lines.length, :>, 1
    assert lines.all? { |line| line.chomp.length <= 80 }
  end
end
