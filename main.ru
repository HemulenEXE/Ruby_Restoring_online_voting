require 'set'
require 'text'
include Text

class VoteAnalyzer
  attr_reader :votes, :merged

  def initialize
    @votes = Hash.new { |h, k| h[k] = { votes: [] } }
    @merged = {}
  end

  def load(file)
    File.foreach(file) do |line|
      if line =~ /candidate: (.+)$/
        name = $1.strip
        ip   = line[/ip: ([\d\.]+)/, 1]
        time = line[/time: ([\d\- :]+)/, 1]
        @votes[name][:votes] << { ip: ip, time: time }
      end
    end
  end

  # Оптимизированный Левенштейн
  def levenshtein(a, b)
    m, n = a.size, b.size
    return n if m == 0
    return m if n == 0

    prev = (0..n).to_a
    cur = Array.new(n+1)

    (1..m).each do |i|
      cur[0] = i
      (1..n).each do |j|
        cost = (a[i-1] == b[j-1]) ? 0 : 1
        cur[j] = [
          prev[j] + 1,
          cur[j-1] + 1,
          prev[j-1] + cost
        ].min
      end
      prev, cur = cur, prev
    end
    prev[n]
  end

  # Объединение имён
  def merge_typos
    sorted = @votes.sort_by { |_, v| v[:votes].size }
    sorted.each do |name, _|
      next if @merged[name]
      target, dist = find_best_match(name)
      if target && (dist <= 2 || (dist <= 4 && @votes[target][:votes].size > 10 * @votes[name][:votes].size))
        merge_into(name, target)
      end
    end
  end

  def find_best_match(name)
    best = nil
    best_dist = 10
    @votes.each_key do |cand|
      next if cand == name
      next if (cand.size - name.size).abs > 2
      next unless cand[0] == name[0]  

      dist = levenshtein(name, cand)
      if dist < best_dist
        best = cand
        best_dist = dist
      end
    end
    [best, best_dist]
  end

  def merge_into(typo, correct)
    return if typo == correct
    @votes[correct][:votes].concat(@votes[typo][:votes])
    @votes.delete(typo)
    @merged[typo] = correct
  end

  # Поиск накрутчиков
  def find_suspicious
  stats = @votes.map do |name, data|
    total = data[:votes].size
    uniq_ips = data[:votes].map { |v| v[:ip] }.uniq.size
    ratio = uniq_ips.zero? ? total : (total.to_f / uniq_ips)

    per_minute = data[:votes].group_by { |v| v[:time][0..15] }.transform_values(&:size)
    max_per_minute = per_minute.values.max || 0

    {
      name: name,
      votes: total,
      uniq_ips: uniq_ips,
      ratio: ratio,
      max_per_minute: max_per_minute
    }
  end


  suspicious = stats.select do |d|
    (d[:ratio] || 0) > 5 || (d[:max_per_minute] || 0) > 3
  end


  sorted = suspicious.sort_by do |d|
    [-(d[:ratio] || 0), -(d[:max_per_minute] || 0)]
  end


  sorted.first(2)
end
end




analyzer = VoteAnalyzer.new
analyzer.load("votes_10.txt")
analyzer.merge_typos

puts "Итоговый топ кандидатов:"
analyzer.votes.sort_by { |_, v| -v[:votes].size }.first(10).each do |name, data|
  puts "#{name}: #{data[:votes].size}"
end


puts "\nПодозрительные кандидаты (накрутка):"
pp analyzer.find_suspicious


