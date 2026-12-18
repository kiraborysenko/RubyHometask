ORDERS = [
  { id: 1, customer: 'Олена', amount: 1200.0, status: :paid, category: :electronics },
  { id: 2, customer: 'Андрій', amount: 450.0, status: :paid, category: :books },
  { id: 3, customer: 'Марія', amount: 800.0, status: :pending, category: :clothing },
  { id: 4, customer: 'Іван', amount: 2500.0, status: :paid, category: :electronics },
  { id: 5, customer: 'Наталія', amount: 300.0, status: :cancelled, category: :books },
  { id: 6, customer: 'Дмитро', amount: 1100.0, status: :paid, category: :clothing }
].map(&:freeze).freeze

module OrderProcessor
  create_discount_rule = ->(percentage, &condition) do
    ->(order) do
      condition.call(order) ? (order[:amount] * (1 - percentage / 100.0)).round(2) : order[:amount]
    end
  end

  DISCOUNT_OVER_1000   = create_discount_rule.call(10) { |o| o[:amount] > 1000 }
  DISCOUNT_BOOKS       = create_discount_rule.call(5)  { |o| o[:category] == :books }
  DISCOUNT_ELECTRONICS = create_discount_rule.call(15) { |o| o[:category] == :electronics }

  module_function

  def filter_orders(orders, &block)
    return orders.dup unless block_given?

    orders.select(&block)
  end

  def apply_discount(order, rule)
    new_amount = rule.call(order)
    order.merge(amount: new_amount)
  end

  def process_orders(orders, operation)
    raise ArgumentError, 'Очікується обʼєкт Proc' unless operation.is_a?(Proc)

    orders.map { |order| operation.call(order) }
  end

  def calculate_stats(orders)
    paid_orders = orders.select { |o| o[:status] == :paid }
    paid_amounts = paid_orders.map { |o| o[:amount] }
    total_paid_amount = paid_amounts.reduce(0.0, :+)

    paid_count = paid_orders.size
    average_paid_amount = paid_count.positive? ? (total_paid_amount / paid_count).round(2) : 0.0

    {
      total_orders: orders.size,
      paid_orders_count: paid_count,
      total_paid_amount: total_paid_amount.round(2),
      average_paid_amount: average_paid_amount
    }
  end
end

paid_electronics = OrderProcessor.filter_orders(ORDERS) do |order|
  order[:status] == :paid && order[:category] == :electronics
end

puts '--- 1. Оплачена електроніка (Block) ---'
puts paid_electronics

discounted_electronics = paid_electronics.map do |order|
  OrderProcessor.apply_discount(order, OrderProcessor::DISCOUNT_ELECTRONICS)
end

puts "\n--- 2. Електроніка зі знижкою 15% (Lambda) ---"
puts discounted_electronics

large_orders = OrderProcessor.filter_orders(ORDERS) { |o| o[:amount] > 1000 }
discounted_large = large_orders.map { |o| OrderProcessor.apply_discount(o, OrderProcessor::DISCOUNT_OVER_1000) }

puts "\n--- Замовлення > 1000 зі знижкою 10% ---"
puts discounted_large

format_order_proc = Proc.new do |order|
  "Замовлення ##{order[:id]} | Клієнт: #{order[:customer]} | Сума: #{order[:amount]} грн | Статус: #{order[:status]}"
end

puts "\n--- 3. Форматований звіт (Proc) ---"
summaries = OrderProcessor.process_orders(discounted_electronics, format_order_proc)
puts summaries

puts "\n--- 4. Загальна статистика початкових замовлень ---"
stats = OrderProcessor.calculate_stats(ORDERS)
puts "Усього замовлень: #{stats[:total_orders]}"
puts "Оплачених замовлень: #{stats[:paid_orders_count]}"
puts "Загальна вартість оплачених: #{stats[:total_paid_amount]} грн"
puts "Середня вартість оплаченого: #{stats[:average_paid_amount]} грн"

puts "\n--- Перевірка незмінності початкового масиву ---"
puts "Перше замовлення в ORDERS залишилось незмінним: #{ORDERS.first}"
