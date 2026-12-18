USERS = [
  {
    name: 'Олександр',
    age: 25,
    email: 'oleksandr@example.com',
    password: 'Password1'
  },
  {
    name: 'Ал',
    age: 16,
    email: 'invalid-email',
    password: 'weak'
  },
  {
    name: 'Марія',
    age: 19,
    email: 'maria@example.com',
    password: 'StrongPassword123',
    parent_email: ''
  },
  {
    name: 'Дмитро',
    age: 20,
    email: 'dmytro@example.com',
    password: 'ValidPass9',
    parent_email: 'parent.dmytro@example.com'
  }
].map(&:freeze).freeze

module UserValidator
  module_function

  def create_min_length_validator(length)
    ->(value) do
      return "Довжина повинна бути щонайменше #{length} символів" unless value.is_a?(String) && value.length >= length

      nil
    end
  end

  def create_max_length_validator(length)
    ->(value) do
      return "Довжина не повинна перевищувати #{length} символів" unless value.is_a?(String) && value.length <= length

      nil
    end
  end

  IS_STRING = ->(val) { val.is_a?(String) ? nil : 'Значення повинно бути рядком' }
  NOT_EMPTY = ->(val) { val.is_a?(String) && !val.strip.empty? ? nil : "Поле є обов'язковим" }

  NAME_LENGTH = ->(val) do
    val.is_a?(String) && val.length.between?(3, 30) ? nil : "Ім'я повинно містити від 3 до 30 символів"
  end

  AGE_RANGE = ->(val) do
    val.is_a?(Integer) && val.between?(18, 100) ? nil : 'Вік повинен бути цілим числом від 18 до 100'
  end

  EMAIL_FORMAT = ->(val) do
    val.is_a?(String) && val.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/) ? nil : 'Некоректний формат email'
  end

  PASSWORD_MIN_LENGTH = create_min_length_validator(8)
  PASSWORD_HAS_DIGIT  = ->(val) { val.is_a?(String) && val.match?(/\d/) ? nil : 'Пароль повинен містити хоча б одну цифру' }
  PASSWORD_HAS_UPPER  = ->(val) { val.is_a?(String) && val.match?(/[A-ZА-ЯІЇЄҐ]/) ? nil : 'Пароль повинен містити хоча б одну велику літеру' }

  def validate(value, rules)
    rules.each_with_object([]) do |rule, errors|
      error = rule.call(value)
      errors << error if error
    end
  end

  def validate_user(user, validators, conditional_rules = [])
    report = validators.each_with_object({}) do |(field, rules), result|
      result[field] = validate(user[field], rules)
    end

    conditional_rules.each do |cond_rule|
      cond_rule.call(user, report)
    end

    report
  end

  def process_users(users, &block)
    raise ArgumentError, 'Необхідно передати блок для обробки' unless block_given?

    users.each(&block)
  end
end

USER_VALIDATORS = {
  name: [UserValidator::IS_STRING, UserValidator::NAME_LENGTH],
  age: [UserValidator::AGE_RANGE],
  email: [UserValidator::EMAIL_FORMAT],
  password: [
    UserValidator::PASSWORD_MIN_LENGTH,
    UserValidator::PASSWORD_HAS_DIGIT,
    UserValidator::PASSWORD_HAS_UPPER
  ]
}.freeze

UNDER_21_PARENT_EMAIL_RULE = Proc.new do |user, report|
  if user[:age].is_a?(Integer) && user[:age] < 21
    parent_rules = [UserValidator::NOT_EMPTY, UserValidator::EMAIL_FORMAT]
    errors = UserValidator.validate(user[:parent_email], parent_rules)
    report[:parent_email] = errors unless errors.empty?
  end
end

UserValidator.process_users(USERS) do |user|
  errors_report = UserValidator.validate_user(user, USER_VALIDATORS, [UNDER_21_PARENT_EMAIL_RULE])

  puts "=== Користувач: #{user[:name]} (вік: #{user[:age]}) ==="
  puts errors_report.inspect

  is_valid = errors_report.values.all?(&:empty?)
  puts is_valid ? 'Статус: Валідний' : 'Статус: Знайдено помилки'
  puts
end

nickname_rule = UserValidator.create_min_length_validator(5)
puts 'Перевірка кастомного правила (мінімум 5 символів) для "Neo":'
puts UserValidator.validate('Neo', [nickname_rule]).inspect
