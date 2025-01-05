# frozen_string_literal: true

require "prism"

module Siso
  class CompileError < StandardError; end

  class Compiler
    # Variables live left of this, temporaries right of it. 64 variables
    # ought to be enough for anybody.
    TEMP_START = 64

    def initialize(source)
      @source = source
      @code = +""
      @pointer = 0
      @variables = {}
      @temps = 0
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
      when Prism::LocalVariableWriteNode
        value = compile_expression(node.value)
        cell = (@variables[node.name] ||= @variables.size)
        go(cell)
        @code << "[-]"
        move(value, cell)
        release(value)
      when Prism::CallNode
        compile_output(node)
      else
        raise CompileError, "not supported: #{node.type}"
      end
    end

    def compile_output(node)
      unless node.receiver.nil? && %i[puts print].include?(node.name)
        raise CompileError, "only puts and print"
      end

      arguments = node.arguments&.arguments || []
      arguments.each do |argument|
        if argument.is_a?(Prism::StringNode)
          print_string(argument.unescaped)
        else
          # TODO: decimal. For now you get the raw byte, so 65 is "A".
          cell = compile_expression(argument)
          go(cell)
          @code << ".[-]"
          release(cell)
        end
      end

      last = arguments.last
      ends_with_newline = last.is_a?(Prism::StringNode) && last.unescaped.end_with?("\n")
      print_string("\n") if node.name == :puts && !ends_with_newline
    end

    # Returns a temporary cell holding the value.
    def compile_expression(node)
      case node
      when Prism::IntegerNode
        cell = temp
        inc(cell, node.value)
        cell
      when Prism::LocalVariableReadNode
        source = @variables.fetch(node.name) { raise CompileError, "unknown variable #{node.name}" }
        cell = temp
        scratch = temp
        move(source, cell, scratch)
        move(scratch, source)
        release(scratch)
        cell
      when Prism::ParenthesesNode
        compile_expression(node.body.body.first)
      when Prism::CallNode
        compile_operator(node)
      else
        raise CompileError, "not supported: #{node.type}"
      end
    end

    def compile_operator(node)
      raise CompileError, "#{node.name} is not an operator" unless node.receiver

      left = compile_expression(node.receiver)
      right = compile_expression(node.arguments.arguments.first)
      case node.name
      when :+
        move(right, left)
      when :-
        go(right)
        @code << "["
        dec(right)
        dec(left)
        go(right)
        @code << "]"
      else
        raise CompileError, "operator #{node.name} is not supported"
      end
      release(right)
      left
    end

    def temp
      cell = TEMP_START + @temps
      @temps += 1
      cell
    end

    def release(cell)
      @temps -= 1
      raise "released cell #{cell} out of order" unless cell == TEMP_START + @temps
    end

    def move(source, *targets)
      go(source)
      @code << "["
      dec(source)
      targets.each { |target| inc(target) }
      go(source)
      @code << "]"
    end

    def inc(cell, amount = 1)
      go(cell)
      @code << "+" * amount
    end

    def dec(cell, amount = 1)
      go(cell)
      @code << "-" * amount
    end

    def go(cell)
      distance = cell - @pointer
      @code << (distance.positive? ? ">" * distance : "<" * -distance)
      @pointer = cell
    end

    def print_string(text)
      cell = temp
      go(cell)
      current = 0
      text.each_byte do |byte|
        diff = byte - current
        @code << (diff.positive? ? "+" * diff : "-" * -diff)
        @code << "."
        current = byte
      end
      @code << "[-]"
      release(cell)
    end
  end

  def self.compile(source)
    Compiler.new(source).compile
  end
end
