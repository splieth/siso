# siso

**Shit in, shit out.** A Ruby to Brainfuck compiler.

You write a small Ruby program. siso hands you back the same program using
only the characters `+-<>[].`, and it prints the same thing.

```console
$ siso run examples/fizzbuzz.rb | head -5
1
2
Fizz
4
Buzz

$ siso compile examples/fizzbuzz.rb | head -3
+>[-]<[->+<]>[-<+>>+<]>[-<+>]+++++++++++++++++++++++++++++++++++++++++++++++++++
+++++++++++++++++++++++++++++++++++++++++++++++++<<[->>>+<<<]>>[->>+<[->-]>[<<[-
]>>->]<<<]>[[-]<+>]<<<+>>[[-]<<->>]<<[->>+<<]>>[[-]<[-<+>>>+<<]>>[-<<+>>]+++++++
```

## Motivation

I hate Ruby. It was built for programmer happiness, and I have checked: I am
a programmer and I am not happy.

At some point I started wondering whether Ruby is useful for anything other
than domain-specific languages and Puppet. Or that cancerous growth called
Ruby on Rails, if it still exists.

siso is what I found. Ruby can be compiled to Brainfuck, a language that is at
least upfront about what it does to you.

It also fixes code review. Reviewers can read Ruby, which is why somebody
always asks "could we rename this?" on a pull request at 4:55 pm on a Friday.
Nobody has ever asked for a rename in a Brainfuck diff, or asked anything else
about one. It gets approved by people who want it off their screen.

There are other benefits I made up afterwards:

- Brainfuck has eight commands, so onboarding takes a coffee break.
- There are no dependencies to update, because there is nothing to depend on.
- The language has not had a breaking change since 1993.
- Whoever maintains the FizzBuzz can never be replaced.

Yes, the compiler itself is written in Ruby. That is technically one more
thing Ruby is useful for, and I refuse to count it.

## Usage

```console
siso compile FILE [-o OUTPUT]   # Ruby in, Brainfuck out (stdout by default)
siso run FILE                   # compile it and run it in the built-in interpreter
```

siso prints errors like `file.rb:12:5: error: arrays are not supported` to
stderr and exits with status 1. It stops at the first error. Collecting all of
them sounded like work.

## What it compiles

The word "Ruby" in the tagline is generous. siso compiles the part of Ruby you
need for FizzBuzz, because FizzBuzz was the finish line and I stopped running
when I crossed it.

| You get | Details |
| --- | --- |
| Integers | Literals `0` to `255`. One Brainfuck cell each. |
| Booleans | `true`, `false` |
| Local variables | `x = 1`, plus `+=`, `-=`, `*=`, `/=`, `%=` |
| Arithmetic | `+ - * / %` |
| Comparisons | `== != < > <= >=` |
| Logic | `&& \|\| !` (and `and`, `or`, `not`), short-circuiting like Ruby |
| Branches | `if / elsif / else`, `unless`, modifier forms, ternary as a statement |
| Loops | `while`, `until`, modifier forms |
| Output | `puts` and `print` with nothing, a string literal, or an Integer expression |

## What it refuses

siso refuses everything else: methods, blocks (`times`, `each`, `upto`),
strings as values, interpolation, arrays, hashes, classes, symbols, floats,
`nil`, `break`, `next`, `case`, `gets`, `if` as an expression, and assignment
inside an expression.

Each of these gets a compile error with a line number. Silently skipping them
would have been less work, and it is the one corner I did not cut.

## Types

Ruby is dynamically typed. A Brainfuck cell is a number between 0 and 255 and
has no opinion on what it means, so siso has to know at compile time.

- Every expression is an Integer or a Boolean.
- A variable keeps the type of its first assignment.
- Conditions must be Booleans. `if x` on an Integer is rejected, because Ruby
  treats `0` as true and you were about to find that out the hard way.
- `puts` cannot print a Boolean. FizzBuzz never needed it.

## Where siso disagrees with Ruby

Any program siso accepts prints what Ruby prints, with three exceptions.

| | Ruby | siso |
| --- | --- | --- |
| Integers | As big as you like, negative if you want | One unsigned byte. `200 + 100` is `44` and `3 - 5` is `254`. Literals outside `0..255` are compile errors. |
| Division by zero | Raises `ZeroDivisionError` | A literal `0` divisor is a compile error. At run time the result is undefined and nothing is raised. Guard it with `x != 0 && ...`. |
| Unassigned variables | Read as `nil` | A variable must be assigned on every path before you read it, otherwise it is a compile error. There is no `nil`. I consider this an improvement. |

## The Brainfuck you get

It targets the most boring dialect there is, so it should run on whatever
interpreter you have lying around:

- 8-bit cells that wrap around
- a tape that only grows to the right, 30,000 cells at most
- no input, so `,` never appears

The output is correct and that is all I can say for it. FizzBuzz comes out at
about 3,400 characters and takes roughly 2.7 million steps, which the built-in
interpreter gets through in about half a second. The single optimisation
deletes instruction pairs that cancel each other out (`+-`, `<>`). Lines are
wrapped at 80 columns in case you want to read them.

## Architecture

```
Ruby source ──Prism──▶ syntax tree ──Compiler──▶ Assembler ──▶ Brainfuck
```

Parsing Ruby is a career, so `Siso::Compiler` (`lib/siso/compiler.rb`) leaves
it to [Prism](https://github.com/ruby/prism). The compiler walks Prism's
syntax tree and turns each node into calls on the assembler, checking types
and assignments on the way. It works from a whitelist of node types, and
anything it doesn't recognise is an error.

`Siso::Assembler` (`lib/siso/assembler.rb`) is a Brainfuck macro assembler and
the file that hurt to write. It hands out tape cells, keeps track of where the
pointer is at compile time, and offers building blocks like `copy`, `divmod`,
`less_than`, `if_else` and `print_decimal`. Each variable gets a fixed cell.
Expressions are computed in temporary cells that are zeroed and reused
afterwards.

`Siso::Interpreter` (`lib/siso/interpreter.rb`) is a Brainfuck interpreter
with no patience. It raises if the program leaves the tape, has unbalanced
brackets or runs past a step limit. A forgiving interpreter would let compiler
bugs through, and then I would have to debug Brainfuck by hand.

`Siso::CLI` wires the three together and is not worth a paragraph.

## Development

Ruby is pinned with [mise](https://mise.jdx.dev) in `mise.toml`.

```console
mise install
mise exec -- bundle install
mise exec -- bundle exec rake test
```

I do not read Brainfuck and I am not going to start, so the tests do it for
me on three levels:

- `test/assembler_test.rb` runs each assembler building block in the
  interpreter and compares the result with Ruby's own arithmetic over a grid
  of boundary values.
- `test/examples_test.rb` runs every file in `examples/` with real Ruby and as
  compiled Brainfuck, and the output has to match byte for byte. To add a
  test, drop a `.rb` file in there.
- `test/compile_error_test.rb` checks the message and position of the error
  for each rejected construct.

Every test is laid out as Given, When, Then.

To add a language feature, write the building block in the assembler with a
test first. Then teach the compiler the Prism node and add an example.

## FAQ

### Should I use this in production?

I can't stop you.

### Will it support methods, arrays or strings?

Each of those is a weekend, and I have plans.

### Is the generated code fast?

No.

### If you hate Ruby, why is the compiler written in Ruby?

The Ruby parser lives there and needs no build step. Laziness beat principle.

### Why is it called siso?

Shit in, shit out. The first half is Ruby and the second half is on me.

## License

MIT
