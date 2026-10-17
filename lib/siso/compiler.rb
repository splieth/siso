# frozen_string_literal: true

require "prism"
require "set"

module Siso
  # Message format: "path:line:column: error: description".
  class CompileError < StandardError; end

  # Lowers a Prism syntax tree to assembler calls. Node types not handled
  # here are errors.
  #
  # Ruby lets a variable hold anything at any time. Here every expression is
  # an Integer or a Boolean, and a variable keeps the type it started with.
  class Compiler
    LINE_WIDTH = 80
    MAX_INTEGER = 255

    INTEGER = "Integer"
    BOOLEAN = "Boolean"

    # An expression's result. The caller must consume or discard the cell.
    Value = Data.define(:cell, :type)

    Variable = Data.define(:cell, :type)

    ARITHMETIC = { :+ => :add, :- => :sub, :* => :mul, :/ => :div, :% => :mod }.freeze
    EQUALITY = { :== => :equal, :!= => :not_equal }.freeze
    ORDERING = {
      :< => :less_than, :> => :greater_than, :<= => :less_or_equal, :>= => :greater_or_equal
    }.freeze
    OUTPUT_METHODS = %i[puts print].freeze

    UNSUPPORTED = {
      Prism::ArrayNode => "arrays are",
      Prism::HashNode => "hashes are",
      Prism::DefNode => "method definitions are",
      Prism::ClassNode => "classes are",
      Prism::ModuleNode => "modules are",
      Prism::SymbolNode => "symbols are",
      Prism::FloatNode => "floats are",
      Prism::RangeNode => "ranges are",
      Prism::NilNode => "nil is",
      Prism::InterpolatedStringNode => "string interpolation is",
      Prism::BreakNode => "break is",
      Prism::NextNode => "next is",
      Prism::ReturnNode => "return is",
      Prism::CaseNode => "case is",
      Prism::CaseMatchNode => "case is",
      Prism::ForNode => "for loops are",
      Prism::BeginNode => "begin blocks are",
      Prism::LambdaNode => "lambdas are",
      Prism::MultiWriteNode => "multiple assignment is",
      Prism::LocalVariableOrWriteNode => "||= is",
      Prism::LocalVariableAndWriteNode => "&&= is",
      Prism::ConstantReadNode => "constants are",
      Prism::ConstantWriteNode => "constants are",
      Prism::GlobalVariableReadNode => "global variables are",
      Prism::GlobalVariableWriteNode => "global variables are",
      Prism::InstanceVariableReadNode => "instance variables are",
      Prism::InstanceVariableWriteNode => "instance variables are",
      Prism::RegularExpressionNode => "regular expressions are",
      Prism::SelfNode => "self is"
    }.freeze

    def initialize(source, path:)
      @source = source
      @path = path
      @asm = Assembler.new
      @variables = {} # name => Variable
      @assigned = Set.new # names assigned on every path to this point
    end

    def compile
      result = Prism.parse(@source)
      if (error = result.errors.first)
        fail_at(error.location, "syntax error: #{error.message}")
      end

      compile_statements(result.value.statements)
      @asm.code.scan(/.{1,#{LINE_WIDTH}}/o).map { |line| "#{line}\n" }.join
    end

    private

    # An empty body arrives as nil, Ruby's answer to everything.
    def compile_statements(statements)
      statements&.body&.each { |node| compile_statement(node) }
    end

    def compile_statement(node)
      case node
      when Prism::LocalVariableWriteNode
        assign(node.name, compile_expression(node.value), node.location)
      when Prism::LocalVariableOperatorWriteNode
        compile_operator_assignment(node)
      when Prism::IfNode
        compile_branches(node.predicate, -> { compile_statements(node.statements) }, -> { compile_else(node.subsequent) })
      when Prism::UnlessNode
        compile_branches(node.predicate, -> { compile_else(node.else_clause) }, -> { compile_statements(node.statements) })
      when Prism::WhileNode
        compile_loop(node, negate: false)
      when Prism::UntilNode
        compile_loop(node, negate: true)
      when Prism::CallNode
        output_call?(node) ? compile_output(node) : @asm.discard(compile_expression(node).cell)
      else
        @asm.discard(compile_expression(node).cell)
      end
    end

    def assign(name, value, location)
      variable = @variables[name]
      if variable && variable.type != value.type
        fail_at(location, "variable '#{name}' is #{with_article(variable.type)} " \
                          "and cannot be assigned #{with_article(value.type)}")
      end

      variable ||= (@variables[name] = Variable.new(cell: @asm.alloc, type: value.type))
      @asm.clear(variable.cell)
      @asm.move(value.cell, variable.cell)
      @asm.free(value.cell)
      @assigned << name
    end

    def compile_operator_assignment(node)
      operator = node.binary_operator
      unless ARITHMETIC.key?(operator)
        fail_at(node.binary_operator_loc, "operator '#{operator}' is not supported")
      end

      current = read_variable(node.name, node.location)
      require_type(current, INTEGER, node.name_loc, "operator '#{operator}' requires Integer operands")
      assign(node.name, arithmetic(operator, current, node.value), node.location)
    end

    # A variable counts as assigned afterwards only if both sides assign it.
    def compile_branches(predicate, if_true, if_false)
      condition = compile_condition(predicate)
      before = @assigned
      outcomes = []
      side = lambda do |body|
        lambda do
          @assigned = before.dup
          body.call
          outcomes << @assigned
        end
      end

      @asm.if_else(condition, nonzero: side.call(if_true), zero: side.call(if_false))
      @assigned = outcomes.reduce(:&)
    end

    # nil, an ElseNode, or an IfNode for elsif.
    def compile_else(node)
      case node
      when nil then nil
      when Prism::ElseNode then compile_statements(node.statements)
      else compile_statement(node)
      end
    end

    # The body may never run, so its assignments do not count afterwards.
    def compile_loop(node, negate:)
      fail_at(node.location, "begin/end loops are not supported") if node.begin_modifier?

      before = @assigned.dup
      condition = compile_loop_condition(node.predicate, negate)
      @asm.while_nonzero(condition) do
        @asm.clear(condition)
        compile_statements(node.statements)
        again = compile_loop_condition(node.predicate, negate)
        @asm.move(again, condition)
        @asm.free(again)
      end
      @asm.free(condition)
      @assigned = before
    end

    def compile_loop_condition(predicate, negate)
      condition = compile_condition(predicate)
      negate ? @asm.logical_not(condition) : condition
    end

    # Ruby thinks 0 is true, so Integers are not accepted as conditions.
    def compile_condition(predicate)
      value = compile_expression(predicate)
      require_type(value, BOOLEAN, predicate.location, "condition must be a Boolean")
      value.cell
    end

    def output_call?(node)
      node.receiver.nil? && OUTPUT_METHODS.include?(node.name) && node.block.nil?
    end

    def compile_output(node)
      arguments = node.arguments&.arguments || []
      fail_at(node.location, "#{node.name} takes at most one argument") if arguments.length > 1

      newline = node.name == :puts
      argument = arguments.first
      case argument
      when nil
        @asm.print_string("\n") if newline
      when Prism::StringNode
        text = argument.unescaped
        # puts adds no newline if the string already ends in one. Ruby calls
        # that convenient.
        text += "\n" if newline && !text.end_with?("\n")
        @asm.print_string(text)
      else
        value = compile_expression(argument)
        fail_at(argument.location, "#{node.name} cannot print a Boolean") if value.type == BOOLEAN
        @asm.print_decimal(value.cell)
        @asm.print_string("\n") if newline
      end
    end

    def compile_expression(node)
      case node
      when Prism::IntegerNode then compile_integer(node)
      when Prism::TrueNode then Value.new(cell: @asm.alloc.tap { |cell| @asm.inc(cell) }, type: BOOLEAN)
      when Prism::FalseNode then Value.new(cell: @asm.alloc, type: BOOLEAN)
      when Prism::LocalVariableReadNode then read_variable(node.name, node.location)
      when Prism::ParenthesesNode then compile_parentheses(node)
      when Prism::CallNode then compile_call(node)
      when Prism::AndNode, Prism::OrNode then compile_logical(node)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode
        fail_at(node.location, "assignment is only supported as a statement")
      when Prism::IfNode
        construct = node.if_keyword_loc ? "if" : "the ternary operator"
        fail_at(node.location, "#{construct} is only supported as a statement")
      when Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode
        fail_at(node.location, "#{node.keyword_loc.slice} is only supported as a statement")
      else unsupported(node)
      end
    end

    def compile_integer(node)
      fail_at(node.location, "negative integers are not supported") if node.value.negative?
      if node.value > MAX_INTEGER
        fail_at(node.location, "integer literal #{node.value} is out of range (0..#{MAX_INTEGER})")
      end

      Value.new(cell: @asm.alloc.tap { |cell| @asm.inc(cell, node.value) }, type: INTEGER)
    end

    def read_variable(name, location)
      unless @assigned.include?(name)
        fail_at(location, "variable '#{name}' might not have been assigned here (siso has no nil)")
      end

      variable = @variables.fetch(name)
      Value.new(cell: @asm.alloc.tap { |cell| @asm.copy(variable.cell, cell) }, type: variable.type)
    end

    def compile_parentheses(node)
      body = node.body.is_a?(Prism::StatementsNode) ? node.body.body : []
      fail_at(node.location, "parentheses must contain exactly one expression") unless body.length == 1

      compile_expression(body.first)
    end

    def compile_call(node)
      arguments = node.arguments&.arguments || []
      location = node.message_loc || node.location
      binary = node.receiver && arguments.length == 1 && node.block.nil?

      # Ruby parses an unassigned bare name as a method call, so a typo and
      # `gets` look alike.
      if node.variable_call? && !Kernel.respond_to?(node.name, true)
        fail_at(location, "undefined local variable or method '#{node.name}'")
      elsif output_call?(node)
        fail_at(location, "#{node.name} is only supported as a statement")
      elsif node.receiver && node.name == :-@
        fail_at(location, "unary minus is not supported")
      elsif node.receiver && node.name == :! && arguments.empty? && node.block.nil?
        compile_negation(node)
      elsif binary && ARITHMETIC.key?(node.name)
        left = integer_operand(node.receiver, node.name)
        arithmetic(node.name, left, arguments.first)
      elsif binary && ORDERING.key?(node.name)
        left = integer_operand(node.receiver, node.name)
        right = integer_operand(arguments.first, node.name)
        Value.new(cell: @asm.public_send(ORDERING[node.name], left.cell, right.cell), type: BOOLEAN)
      elsif binary && EQUALITY.key?(node.name)
        compile_equality(node, arguments.first)
      elsif node.name.match?(/\A\W/)
        fail_at(location, "operator '#{node.name}' is not supported")
      else
        fail_at(location, "calls to '#{node.name}' are not supported")
      end
    end

    def compile_negation(node)
      operand = compile_expression(node.receiver)
      require_type(operand, BOOLEAN, node.receiver.location, "operator '!' requires a Boolean operand")
      Value.new(cell: @asm.logical_not(operand.cell), type: BOOLEAN)
    end

    def compile_equality(node, right_node)
      left = compile_expression(node.receiver)
      right = compile_expression(right_node)
      unless left.type == right.type
        fail_at(node.message_loc, "cannot compare #{left.type} with #{right.type}")
      end

      Value.new(cell: @asm.public_send(EQUALITY[node.name], left.cell, right.cell), type: BOOLEAN)
    end

    # The right side only runs when it decides the result.
    def compile_logical(node)
      operator = node.is_a?(Prism::AndNode) ? "&&" : "||"
      left = boolean_operand(node.left, operator)
      result = @asm.alloc
      take_right = lambda do
        right = boolean_operand(node.right, operator)
        @asm.move(right.cell, result)
        @asm.free(right.cell)
      end

      if operator == "&&"
        @asm.if_else(left.cell, nonzero: take_right, zero: -> {})
      else
        @asm.if_else(left.cell, nonzero: -> { @asm.inc(result) }, zero: take_right)
      end
      Value.new(cell: result, type: BOOLEAN)
    end

    # `left` is already evaluated, `right_node` is not.
    def arithmetic(operator, left, right_node)
      dividing = %i[/ %].include?(operator)
      if dividing && right_node.is_a?(Prism::IntegerNode) && right_node.value.zero?
        fail_at(right_node.location, "division by zero")
      end

      right = integer_operand(right_node, operator)
      cell =
        if dividing
          quotient, remainder = @asm.divmod(left.cell, right.cell)
          wanted, unwanted = operator == :/ ? [quotient, remainder] : [remainder, quotient]
          @asm.discard(unwanted)
          wanted
        else
          @asm.public_send(ARITHMETIC[operator], left.cell, right.cell)
        end
      Value.new(cell: cell, type: INTEGER)
    end

    def integer_operand(node, operator)
      value = compile_expression(node)
      require_type(value, INTEGER, node.location, "operator '#{operator}' requires Integer operands")
      value
    end

    def boolean_operand(node, operator)
      value = compile_expression(node)
      require_type(value, BOOLEAN, node.location, "operator '#{operator}' requires Boolean operands")
      value
    end

    def require_type(value, type, location, requirement)
      fail_at(location, "#{requirement}, got #{value.type}") unless value.type == type
    end

    def with_article(type)
      type == INTEGER ? "an Integer" : "a Boolean"
    end

    def unsupported(node)
      message =
        if node.is_a?(Prism::StringNode)
          "strings are only supported as a literal argument to puts or print"
        elsif (what = UNSUPPORTED[node.class])
          "#{what} not supported"
        else
          "this Ruby construct is not supported (#{node.class.name.delete_prefix("Prism::")})"
        end
      fail_at(node.location, message)
    end

    def fail_at(location, message)
      raise CompileError, "#{@path}:#{location.start_line}:#{location.start_column + 1}: error: #{message}"
    end
  end

  # `path` only appears in error messages.
  def self.compile(source, path: "-")
    Compiler.new(source, path: path).compile
  end
end
