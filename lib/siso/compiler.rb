# frozen_string_literal: true

require "ripper"

module Siso
  class CompileError < StandardError; end

  class Compiler
    def initialize(source)
      @source = source
      @code = +""
    end

    def compile
      sexp = Ripper.sexp(@source) or raise CompileError, "syntax error"
      _program, statements = sexp
      statements.each { |statement| compile_statement(statement) }
      @code
    end

    private

    # puts "hi" comes out as
    # [:command, [:@ident, "puts", [1, 0]], [:args_add_block, [[:string_literal, ...]], false]]
    def compile_statement(statement)
      case statement
      in [:command, [:@ident, "puts" | "print" => name, _], [:args_add_block, [argument], false]]
        text = string_literal(argument)
        text += "\n" if name == "puts"
        print_string(text)
      in [:void_stmt]
        nil
      else
        raise CompileError, "no idea what this is: #{statement.inspect}"
      end
    end

    def string_literal(node)
      case node
      in [:string_literal, [:string_content, [:@tstring_content, text, _]]]
        # Ripper hands back the escapes as written. undump turns "\\n" into a
        # newline. Do not look at this too closely.
        "\"#{text}\"".undump
      in [:string_literal, [:string_content]]
        ""
      else
        raise CompileError, "only string literals, got #{node.inspect}"
      end
    end

    def print_string(text)
      current = 0
      text.each_byte do |byte|
        diff = byte - current
        @code << (diff.positive? ? "+" * diff : "-" * -diff)
        @code << "."
        current = byte
      end
      @code << "[-]"
    end
  end

  def self.compile(source)
    Compiler.new(source).compile
  end
end
