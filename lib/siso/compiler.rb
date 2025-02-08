# frozen_string_literal: true

require "prism"

module Siso
  class CompileError < StandardError; end

  # Walks the Prism tree and tells the assembler what to do.
  class Compiler
    ARITHMETIC = { :+ => :add, :- => :sub, :* => :mul, :/ => :div, :% => :mod }.freeze
    OUTPUT_METHODS = %i[puts print].freeze

    def initialize(source)
      @source = source
      @asm = Assembler.new
      @variables = {} # name => cell
    end

    def compile
      result = Prism.parse(@source)
      raise CompileError, "syntax error: #{result.errors.first.message}" if result.failure?

      compile_statements(result.value.statements)
      @asm.code
    end

    private

    def compile_statements(statements)
      statements&.body&.each { |node| compile_statement(node) }
    end

    def compile_statement(node)
      case node
      when Prism::LocalVariableWriteNode
        assign(node.name, compile_expression(node.value))
      when Prism::LocalVariableOperatorWriteNode
        current = read_variable(node.name)
        assign(node.name, arithmetic(node.binary_operator, current, compile_expression(node.value)))
      when Prism::CallNode
        output_call?(node) ? compile_output(node) : @asm.discard(compile_expression(node))
      else
        @asm.discard(compile_expression(node))
      end
    end

    def assign(name, value)
      variable = (@variables[name] ||= @asm.alloc)
      @asm.clear(variable)
      @asm.move(value, variable)
      @asm.free(value)
    end

    def output_call?(node)
      node.receiver.nil? && OUTPUT_METHODS.include?(node.name)
    end

    def compile_output(node)
      arguments = node.arguments&.arguments || []
      raise CompileError, "#{node.name} takes at most one argument" if arguments.length > 1

      newline = node.name == :puts
      argument = arguments.first
      case argument
      when nil
        @asm.print_string("\n") if newline
      when Prism::StringNode
        text = argument.unescaped
        text += "\n" if newline && !text.end_with?("\n")
        @asm.print_string(text)
      else
        @asm.print_decimal(compile_expression(argument))
        @asm.print_string("\n") if newline
      end
    end

    # Returns a fresh cell with the value. The caller frees it.
    def compile_expression(node)
      case node
      when Prism::IntegerNode then @asm.alloc.tap { |cell| @asm.inc(cell, node.value) }
      when Prism::LocalVariableReadNode then read_variable(node.name)
      when Prism::ParenthesesNode then compile_expression(node.body.body.first)
      when Prism::CallNode then compile_call(node)
      else raise CompileError, "not supported: #{node.type}"
      end
    end

    def read_variable(name)
      variable = @variables.fetch(name) { raise CompileError, "undefined variable #{name}" }
      @asm.alloc.tap { |cell| @asm.copy(variable, cell) }
    end

    def compile_call(node)
      arguments = node.arguments&.arguments || []
      unless node.receiver && arguments.length == 1
        raise CompileError, "calls to #{node.name} are not supported"
      end

      arithmetic(node.name, compile_expression(node.receiver), compile_expression(arguments.first))
    end

    def arithmetic(operator, left, right)
      raise CompileError, "operator #{operator} is not supported" unless ARITHMETIC.key?(operator)

      return @asm.public_send(ARITHMETIC[operator], left, right) unless %i[/ %].include?(operator)

      quotient, remainder = @asm.divmod(left, right)
      wanted, unwanted = operator == :/ ? [quotient, remainder] : [remainder, quotient]
      @asm.discard(unwanted)
      wanted
    end
  end

  def self.compile(source)
    Compiler.new(source).compile
  end
end
