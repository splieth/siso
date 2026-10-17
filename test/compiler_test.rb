# frozen_string_literal: true

require "test_helper"

class CompilerTest < Minitest::Test
  def run_siso(source)
    Siso::Interpreter.run(Siso.compile(source), max_steps: 5_000_000)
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

  def test_if_else_picks_the_matching_branch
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
    output = run_siso(source)
    assert_equal "yes\nno\n", output
  end

  def test_if_without_else_can_be_skipped
    source = %(if false\n  puts "inside"\nend\nputs "after")
    output = run_siso(source)
    assert_equal "after\n", output
  end

  def test_elsif_chains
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
    outputs = [1, 2, 3, 4].map { |x| run_siso(format(source, x)) }
    assert_equal ["one\n", "two\n", "three\n", "many\n"], outputs
  end

  def test_nested_ifs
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
    output = run_siso(source)
    assert_equal "inner\n", output
  end

  def test_unless_with_and_without_else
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
    output = run_siso(source)
    assert_equal "a\nc\n", output
  end

  def test_modifier_if_and_unless
    source = <<~RUBY
      x = 1
      puts "a" if x == 1
      puts "b" if x == 2
      puts "c" unless x == 1
      puts "d" unless x == 2
    RUBY
    output = run_siso(source)
    assert_equal "a\nd\n", output
  end

  def test_ternary_as_a_statement
    source = '1 == 2 ? puts("a") : puts("b")'
    output = run_siso(source)
    assert_equal "b\n", output
  end

  def test_comparison_operators_match_ruby
    pairs = [[1, 2], [2, 2], [3, 2], [0, 255], [255, 0], [0, 0]]
    operators = %i[== != < > <= >=]
    sources = operators.map do |operator|
      pairs.map { |a, b| %(if #{a} #{operator} #{b} then print "T" else print "F" end\n) }.join
    end
    outputs = sources.map { |source| run_siso(source) }
    expected = operators.map do |operator|
      pairs.map { |a, b| a.public_send(operator, b) ? "T" : "F" }.join
    end
    assert_equal operators.zip(expected), operators.zip(outputs)
  end

  def test_boolean_variables_and_equality
    source = <<~RUBY
      done = false
      done = true
      puts "done" if done
      puts "same" if done == true
      puts "different" if done != true
    RUBY
    output = run_siso(source)
    assert_equal "done\nsame\n", output
  end

  def test_negation
    source = <<~RUBY
      puts "a" if !(1 == 2)
      puts "b" if not false
      puts "c" if !true
    RUBY
    output = run_siso(source)
    assert_equal "a\nb\n", output
  end

  def test_and_or_truth_tables
    values = [true, false]
    source = values.product(values).map do |a, b|
      %(print "A" if #{a} && #{b}\nprint "a" unless #{a} && #{b}\n) +
        %(print "O" if #{a} || #{b}\nprint "o" unless #{a} || #{b}\n)
    end.join
    output = run_siso(source)
    assert_equal "AOaOaOao", output
  end

  def test_and_or_keywords
    source = %(puts "a" if (true and true)\nputs "b" if (false or true))
    output = run_siso(source)
    assert_equal "a\nb\n", output
  end

  def test_a_division_guarded_by_and_is_safe
    source = <<~RUBY
      x = 0
      if x != 0 && 10 / x > 1
        puts "big"
      else
        puts "safe"
      end
    RUBY
    output = run_siso(source)
    assert_equal "safe\n", output
  end

  def test_a_variable_assigned_in_both_branches_is_usable_afterwards
    source = <<~RUBY
      if 1 > 2
        x = 1
      else
        x = 2
      end
      puts x
    RUBY
    output = run_siso(source)
    assert_equal "2\n", output
  end

  def test_while_counts
    source = <<~RUBY
      i = 1
      while i <= 5
        puts i
        i += 1
      end
    RUBY
    output = run_siso(source)
    assert_equal "1\n2\n3\n4\n5\n", output
  end

  def test_while_with_a_false_condition_never_runs
    source = %(while false\n  puts "never"\nend\nputs "end")
    output = run_siso(source)
    assert_equal "end\n", output
  end

  def test_until_counts_down
    source = <<~RUBY
      i = 3
      until i == 0
        puts i
        i -= 1
      end
    RUBY
    output = run_siso(source)
    assert_equal "3\n2\n1\n", output
  end

  def test_modifier_while_and_until
    source = <<~RUBY
      i = 0
      i += 1 while i < 5
      puts i
      i -= 1 until i == 0
      puts i
    RUBY
    output = run_siso(source)
    assert_equal "5\n0\n", output
  end

  def test_nested_loops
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
    output = run_siso(source)
    assert_equal "1 2 3 \n2 4 6 \n3 6 9 \n", output
  end

  def test_a_variable_first_assigned_inside_a_loop_keeps_working_across_iterations
    source = <<~RUBY
      i = 0
      while i < 3
        double = i * 2
        puts double
        i += 1
      end
    RUBY
    output = run_siso(source)
    assert_equal "0\n2\n4\n", output
  end

  def test_loops_and_branches_combine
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
    output = run_siso(source)
    assert_equal "1\neven\n3\neven\n", output
  end

  def test_an_empty_program_prints_nothing
    source = "# nothing to see here\n"
    output = run_siso(source)
    assert_equal "", output
  end

  def test_output_is_wrapped_at_80_columns
    source = %(puts "#{"siso " * 40}")
    lines = Siso.compile(source).lines
    assert_operator lines.length, :>, 1
    assert lines.all? { |line| line.chomp.length <= 80 }
  end
end
