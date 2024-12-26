# frozen_string_literal: true

require "test_helper"

class InterpreterTest < Minitest::Test
  # Hello World from the Brainfuck Wikipedia article.
  HELLO_WORLD = "++++++++[>++++[>++>+++>+++>+<<<<-]>+>+>->>+[<]<-]>>.>---.+++++++..+++." \
                ">>.<-.<.+++.------.--------.>>+.>++."

  def test_prints_the_byte_in_the_current_cell
    code = "+" * 65 + "."
    output = Siso::Interpreter.run(code)
    assert_equal "A", output
  end

  def test_runs_loops_and_pointer_movement
    code = HELLO_WORLD
    output = Siso::Interpreter.run(code)
    assert_equal "Hello World!\n", output
  end

  def test_decrementing_zero_wraps_to_255
    code = "-."
    output = Siso::Interpreter.run(code)
    assert_equal "\xFF".b, output
  end

  def test_incrementing_255_wraps_to_zero
    code = "+" * 256 + "."
    output = Siso::Interpreter.run(code)
    assert_equal "\x00".b, output
  end

  def test_reads_input_bytes
    code = ",>,.<."
    output = Siso::Interpreter.run(code, input: "ab")
    assert_equal "ba", output
  end

  def test_reading_past_the_end_of_input_stores_zero
    code = "+++,."
    output = Siso::Interpreter.run(code, input: "")
    assert_equal "\x00".b, output
  end

  def test_ignores_characters_that_are_not_commands
    code = "+ one\n+ two\n. print"
    output = Siso::Interpreter.run(code)
    assert_equal "\x02".b, output
  end

  def test_rejects_a_closing_bracket_without_an_opening_one
    code = "+]"
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code) }
    assert_equal "unmatched ] at offset 1", error.message
  end

  def test_rejects_an_opening_bracket_without_a_closing_one
    code = ".[[-]"
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code) }
    assert_equal "unmatched [ at offset 1", error.message
  end

  def test_allows_reaching_the_last_cell
    code = ">" * 29_999 + "+."
    output = Siso::Interpreter.run(code)
    assert_equal "\x01".b, output
  end
end
