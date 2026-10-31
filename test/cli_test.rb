# frozen_string_literal: true

require "test_helper"
require "stringio"
require "tmpdir"

class CLITest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir("siso")
    @out = StringIO.new
    @err = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def write(name, content)
    File.join(@dir, name).tap { |path| File.write(path, content) }
  end

  def siso(*argv)
    Siso::CLI.run(argv, out: @out, err: @err)
  end

  def test_compile_writes_brainfuck_to_stdout
    # Given
    path = write("hi.rb", 'puts "hi"')

    # When
    status = siso("compile", path)

    # Then
    assert_equal 0, status
    assert_equal "hi\n", Siso::Interpreter.run(@out.string)
    assert_empty @err.string
  end

  def test_compile_writes_to_a_file_with_dash_o
    # Given
    path = write("hi.rb", 'puts "hi"')
    target = File.join(@dir, "hi.bf")

    # When
    status = siso("compile", path, "-o", target)

    # Then
    assert_equal 0, status
    assert_empty @out.string
    assert_equal "hi\n", Siso::Interpreter.run(File.read(target))
  end

  def test_run_compiles_and_executes
    # Given
    path = write("hi.rb", 'puts "hi"')

    # When
    status = siso("run", path)

    # Then
    assert_equal 0, status
    assert_equal "hi\n", @out.string
  end

  def test_compile_errors_go_to_stderr_with_exit_status_1
    # Given
    path = write("bad.rb", "[1]")

    # When
    status = siso("compile", path)

    # Then
    assert_equal 1, status
    assert_equal "#{path}:1:1: error: arrays are not supported\n", @err.string
    assert_empty @out.string
  end

  def test_a_missing_file_is_reported
    # Given
    path = File.join(@dir, "nope.rb")

    # When
    status = siso("run", path)

    # Then
    assert_equal 1, status
    assert_match(/\Asiso: cannot read .*nope\.rb/, @err.string)
  end

  def test_unknown_commands_print_usage_with_exit_status_2
    # Given
    command = "frobnicate"

    # When
    status = siso(command)

    # Then
    assert_equal 2, status
    assert_match(/\Ausage: siso compile FILE \[-o OUTPUT\]\n       siso run FILE\n/, @err.string)
  end
end
