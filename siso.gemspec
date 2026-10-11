# frozen_string_literal: true

require_relative "lib/siso/version"

Gem::Specification.new do |spec|
  spec.name = "siso"
  spec.version = Siso::VERSION
  spec.authors = ["Matthias Splieth"]
  spec.summary = "Shit in, shit out: a Ruby to Brainfuck compiler."
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.4"

  spec.files = Dir["lib/**/*.rb", "exe/*", "LICENSE", "README.md"]
  spec.bindir = "exe"
  spec.executables = ["siso"]
  spec.require_paths = ["lib"]

  spec.add_dependency "prism"
end
