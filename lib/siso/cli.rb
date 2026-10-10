# frozen_string_literal: true

module Siso
  module CLI
    USAGE = <<~USAGE
      usage: siso compile FILE [-o OUTPUT]
             siso run FILE
    USAGE

    # Returns the exit status.
    def self.run(argv, out: $stdout, err: $stderr)
      case argv
      in ["compile", path]
        out.write(compile_file(path))
      in ["compile", path, "-o", target]
        File.write(target, compile_file(path))
      in ["run", path]
        out.write(Interpreter.run(compile_file(path)))
      else
        err.write(USAGE)
        return 2
      end
      0
    rescue CompileError => e
      err.puts(e.message)
      1
    rescue SystemCallError => e
      err.puts("siso: cannot read #{path}: #{e.message}")
      1
    end

    def self.compile_file(path)
      Siso.compile(File.read(path), path: path)
    end
    private_class_method :compile_file
  end
end
