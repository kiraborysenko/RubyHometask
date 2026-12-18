class EventBus
  def initialize
    @subscribers = Hash.new { |hash, key| hash[key] = [] }
    @filters = Hash.new { |hash, key| hash[key] = [] }
    @middlewares = []
    @error_handlers = []
    @next_id = 0
    @event_log = []
  end

  def subscribe(event, &block)
    raise ArgumentError, "Необхідно передати блок обробника" unless block_given?

    id = (@next_id += 1)
    @subscribers[event] << { id: id, handler: block }
    id
  end

  def unsubscribe(event, id)
    return false unless @subscribers.key?(event)

    removed = @subscribers[event].reject! { |sub| sub[:id] == id }
    !removed.nil?
  end

  def use(middleware)
    unless middleware.is_a?(Proc)
      raise ArgumentError, "Middleware має бути Proc або Lambda"
    end

    @middlewares << middleware
    self
  end

  def add_filter(event, predicate)
    unless predicate.is_a?(Proc)
      raise ArgumentError, "Фільтр має бути Lambda/Proc"
    end

    @filters[event] << predicate
    self
  end

  def on_error(&block)
    raise ArgumentError, "Необхідно передати блок обробника помилок" unless block_given?

    @error_handlers << block
    self
  end

  def publish(event, payload = nil)
    if filtered_out?(event, payload)
      record_event(:rejected)
      return false
    end

    record_event(:published)

    pipeline = build_middleware_pipeline(event)
    pipeline.call(payload)
    true
  end

  def create_rate_limiter(limit)
    count = 0
    ->(_payload) do
      if count < limit
        count += 1
        true
      else
        false
      end
    end
  end

  def stats
    counts = @event_log.each_with_object(Hash.new(0)) do |status, acc|
      acc[status] += 1
    end

    {
      published: counts[:published],
      succeeded: counts[:succeeded],
      errors: counts[:errors],
      rejected: counts[:rejected]
    }
  end

  private

  def filtered_out?(event, payload)
    @filters[event].any? { |predicate| !predicate.call(payload) }
  end

  def build_middleware_pipeline(event)
    dispatch_to_subscribers = ->(final_payload) do
      @subscribers[event].each do |subscriber|
        invoke_subscriber(event, subscriber, final_payload)
      end
    end

    @middlewares.reverse.reduce(dispatch_to_subscribers) do |next_handler, middleware|
      ->(current_payload) do
        middleware.call(current_payload, next_handler)
      end
    end
  end

  def invoke_subscriber(event, subscriber, payload)
    subscriber[:handler].call(payload)
    record_event(:succeeded)
  rescue StandardError => e
    record_event(:errors)
    notify_error_handlers(event, e, subscriber[:id])
  end

  def notify_error_handlers(event, error, subscriber_id)
    @error_handlers.each do |handler|
      handler.call(event, error, subscriber_id)
    end
  end

  def record_event(status)
    @event_log << status
  end
end


if __FILE__ == $PROGRAM_NAME
  bus = EventBus.new

  bus.on_error do |event, error, sub_id|
    puts "[ERROR] Подія: #{event}, Підписник ##{sub_id}, Помилка: #{error.message}"
  end

  logger_mw = proc do |payload, next_handler|
    puts "[MW 1] Отримано дані: #{payload.inspect}"
    next_handler.call(payload)
    puts "[MW 1] Завершено обробку"
  end

  enrich_mw = ->(payload, next_handler) do
    if payload.is_a?(Hash) && payload[:blocked]
      puts "[MW 2] Подію заблоковано middleware!"
      next
    end

    enriched = payload.is_a?(Hash) ? payload.merge(processed: true) : payload
    puts "[MW 2] Збагачено дані: #{enriched.inspect}"
    next_handler.call(enriched)
  end

  bus.use(logger_mw).use(enrich_mw)

  bus.add_filter(:user_registered, ->(p) { !p[:email].nil? && !p[:email].empty? })
  bus.add_filter(:user_registered, bus.create_rate_limiter(2))

  bus.subscribe(:user_registered) do |data|
    puts "-> [Підписник 1] Відправка вітального листа на #{data[:email]} (processed=#{data[:processed]})"
  end

  sub2 = bus.subscribe(:user_registered) do |_data|
    raise "Тимчасовий збій сервісу аналітики"
  end

  bus.subscribe(:user_registered) do |data|
    puts "-> [Підписник 3] Запис у БД: #{data[:email]}"
  end

  puts "--- Публікація 1 (успішна, sub2 впаде, але sub3 відпрацює) ---"
  bus.publish(:user_registered, { email: "alice@example.com" })

  puts "\n--- Публікація 2 (відхилена фільтром через порожній email) ---"
  bus.publish(:user_registered, { email: "" })

  puts "\n--- Публікація 3 (зупинена middleware) ---"
  bus.publish(:user_registered, { email: "bob@example.com", blocked: true })

  puts "\n--- Публікація 4 (відхилена rate limiter'ом, бо ліміт 2 вичерпано) ---"
  bus.publish(:user_registered, { email: "charlie@example.com" })

  puts "\n--- Відписка sub2 та статистика ---"
  bus.unsubscribe(:user_registered, sub2)
  puts "Статистика: #{bus.stats}"
end
