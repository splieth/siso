# frozen_string_literal: true

module Siso
  class Interpreter
    TAPE_SIZE = 30_000

    class Error < StandardError; end

    def self.run(code, input: "")
      new(code).run(input)
    end

    def initialize(code)
      @code = code
      @jumps = match_brackets
    end

    def run(input)
      tape = Array.new(TAPE_SIZE, 0)
      pointer = 0
      pc = 0
      input = input.bytes
      output = +""

      while pc < @code.length
        case @code[pc]
        when "+" then tape[pointer] = (tape[pointer] + 1) % 256
        when "-" then tape[pointer] = (tape[pointer] - 1) % 256
        when ">" then pointer += 1
        when "<" then pointer -= 1
        when "." then output << tape[pointer].chr
        when "," then tape[pointer] = input.shift || 0
        when "[" then pc = @jumps[pc] if tape[pointer].zero?
        when "]" then pc = @jumps[pc] unless tape[pointer].zero?
        end
        pc += 1
      end

      output
    end

    private

    def match_brackets
      jumps = {}
      open = []
      @code.each_char.with_index do |command, offset|
        case command
        when "[" then open.push(offset)
        when "]"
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
