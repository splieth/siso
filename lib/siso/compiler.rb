# frozen_string_literal: true

require "prism"

module Siso
  class CompileError < StandardError; end

  class Compiler
    def initialize(source)
      @source = source
      @code = +""
    end

    def compile
      result = Prism.parse(@source)
      raise CompileError, result.errors.first.message if result.failure?

      result.value.statements.body.each { |node| compile_statement(node) }
      @code
    end

    private

    def compile_statement(node)
      case node
      when Prism::CallNode
        compile_output(node)
      else
        raise CompileError, "not supported: #{node.type}"
      end
    end

    def compile_output(node)
      raise CompileError, "only puts and print" unless %i[puts print].include?(node.name)

      arguments = node.arguments&.arguments || []
      text = arguments.map { |argument| literal_text(argument) }.join
      text += "\n" if node.name == :puts && !text.end_with?("\n")
      print_string(text)
    end

    # Integers are known at compile time, so they get printed as text. Cheating,
    # but nobody can prove it.
    def literal_text(node)
      case node
      when Prism::StringNode then node.unescaped
      when Prism::IntegerNode then node.value.to_s
      else raise CompileError, "only literals for now"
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
