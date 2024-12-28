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
      text = arguments.map { |argument| string_literal(argument) }.join
      text += "\n" if node.name == :puts && !text.end_with?("\n")
      print_string(text)
    end

    def string_literal(node)
      raise CompileError, "only string literals for now" unless node.is_a?(Prism::StringNode)

      node.unescaped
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
