# Primes below 100 by trial division.
n = 2
while n < 100
  prime = true
  divisor = 2
  while divisor * divisor <= n
    prime = false if n % divisor == 0
    divisor += 1
  end
  puts n if prime
  n += 1
end
