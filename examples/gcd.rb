# Euclid's algorithm.
a = 252
b = 105
until b == 0
  rest = a % b
  a = b
  b = rest
end
print "gcd: "
puts a
