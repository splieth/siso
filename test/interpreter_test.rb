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

  def test_rejects_moving_left_of_the_first_cell
    code = "><<"
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code) }
    assert_match(/\Apointer moved left of cell 0 at offset 2\n/, error.message)
  end

  def test_rejects_moving_past_the_last_cell
    code = ">" * 30_000
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code) }
    assert_match(/\Apointer moved past cell 29999 at offset 29999\n/, error.message)
  end

  def test_allows_reaching_the_last_cell
    code = ">" * 29_999 + "+."
    output = Siso::Interpreter.run(code)
    assert_equal "\x01".b, output
  end

  def test_rejects_programs_that_exceed_the_step_limit
    code = "+[]"
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code, max_steps: 1_000) }
    assert_match(/\Astep limit of 1000 exceeded at offset 2\n/, error.message)
  end

  def test_runtime_errors_show_the_tape_with_the_pointer_marked
    code = "++>>+++<+"
    error = assert_raises(Siso::Interpreter::Error) { Siso::Interpreter.run(code, max_steps: 8) }
    assert_equal "0:2 >1:0 2:3", error.message.lines.last
  end

  def test_execute_exposes_output_tape_and_pointer
    code = "++>>+++.<"
    result = Siso::Interpreter.execute(code)
    assert_equal "\x03".b, result.output
    assert_equal [2, 0, 3], result.tape
    assert_equal 1, result.pointer
    assert_equal "0:2 >1:0 2:3", result.dump
  end
end
