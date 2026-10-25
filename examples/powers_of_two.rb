power = 1
until power == 128
  print power
  print ", "
  power *= 2
end
puts power
puts "Any more and the cell overflows." unless power < 128 || power > 128
