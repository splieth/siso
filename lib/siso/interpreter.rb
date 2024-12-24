# frozen_string_literal: true

module Siso
  class Interpreter
    def self.run(code, input: "")
      new(code).run(input)
    end

    def initialize(code)
      @code = code
    end

    def run(input)
      tape = Array.new(30_000, 0)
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
        when "["
          if tape[pointer].zero?
            depth = 1
            while depth.positive?
              pc += 1
              depth += 1 if @code[pc] == "["
              depth -= 1 if @code[pc] == "]"
            end
          end
        when "]"
          unless tape[pointer].zero?
            depth = 1
            while depth.positive?
              pc -= 1
              depth -= 1 if @code[pc] == "["
              depth += 1 if @code[pc] == "]"
            end
          end
        end
        pc += 1
      end

      output
    end
  end
end
