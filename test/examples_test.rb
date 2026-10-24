# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbconfig"

# Ruby is the reference here, for once: each example must print the same
# bytes as Brainfuck.
class ExamplesTest < Minitest::Test
  EXAMPLES = Dir[File.expand_path("../examples/*.rb", __dir__)].sort

  def test_there_are_examples
    examples = EXAMPLES
    refute_empty examples
  end

  EXAMPLES.each do |path|
    define_method("test_#{File.basename(path, ".rb")}_matches_ruby") do
      expected, status = Open3.capture2(RbConfig.ruby, path, binmode: true)
      raise "ruby failed on #{path}" unless status.success?
      brainfuck = Siso.compile(File.read(path), path: path)
      output = Siso::Interpreter.run(brainfuck, max_steps: 50_000_000)
      assert_equal expected, output
    end
  end
end
