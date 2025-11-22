# frozen_string_literal: true

module Siso
  # Strict Brainfuck interpreter: 8-bit wrapping cells, 30,000 cells to the
  # right, EOF reads as 0. Raises on anything a correct program never does.
  class Interpreter
    TAPE_SIZE = 30_000

    class Error < StandardError; end

    # `tape` ends at the rightmost cell the pointer visited.
    Result = Data.define(:output, :tape, :pointer, :steps) do
      def dump
        Interpreter.dump(tape, pointer)
      end
    end

    def self.run(code, input: "", max_steps: nil)
      execute(code, input: input, max_steps: max_steps).output
    end

    def self.execute(code, input: "", max_steps: nil)
      new(code).execute(input: input, max_steps: max_steps)
    end

    def self.dump(tape, pointer)
      tape.each_with_index.map { |value, index| "#{">" if index == pointer}#{index}:#{value}" }.join(" ")
    end

    def initialize(code)
      @code = code
      @jumps = match_brackets
    end

    def execute(input: "", max_steps: nil)
      tape = Array.new(TAPE_SIZE, 0)
      pointer = 0
      rightmost = 0
      pending_input = input.bytes
      output = +"".b
      steps = 0
      pc = 0
      length = @code.bytesize

      fail_at = lambda do |problem|
        raise Error, "#{problem} at offset #{pc}\n#{Interpreter.dump(tape[0..rightmost], pointer)}"
      end

      while pc < length
        command = @code.getbyte(pc)
        unless COMMANDS.include?(command)
          pc += 1
          next
        end

        fail_at.call("step limit of #{max_steps} exceeded") if steps == max_steps
        steps += 1

        case command
        when PLUS then tape[pointer] = (tape[pointer] + 1) & 255
        when MINUS then tape[pointer] = (tape[pointer] - 1) & 255
        when RIGHT
          fail_at.call("pointer moved past cell #{TAPE_SIZE - 1}") if pointer == TAPE_SIZE - 1
          pointer += 1
          rightmost = pointer if pointer > rightmost
        when LEFT
          fail_at.call("pointer moved left of cell 0") if pointer.zero?
          pointer -= 1
        when DOT then output << tape[pointer]
        when COMMA then tape[pointer] = pending_input.shift || 0
        when OPEN then pc = @jumps[pc] if tape[pointer].zero?
        when CLOSE then pc = @jumps[pc] unless tape[pointer].zero?
        end

        pc += 1
      end

      Result.new(output: output, tape: tape[0..rightmost], pointer: pointer, steps: steps)
    end

    COMMANDS = "+-><.,[]".bytes.freeze
    PLUS, MINUS, RIGHT, LEFT, DOT, COMMA, OPEN, CLOSE = COMMANDS

    private

    def match_brackets
      jumps = {}
      open = []
      @code.each_byte.with_index do |command, offset|
        case command
        when OPEN then open.push(offset)
        when CLOSE
          start = open.pop or raise Error, "unmatched ] at offset #{offset}"
          jumps[start] = offset
          jumps[offset] = start
        end
      end
      raise Error, "unmatched [ at offset #{open.first}" unless open.empty?

      jumps
    end
  end
end
