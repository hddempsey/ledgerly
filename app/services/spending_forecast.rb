class SpendingForecast
  Row = Struct.new(:posted, :pending, :bills, :daily, :remaining_days, :entries) do
    def total
      (posted + bills + daily * remaining_days).round(2)
    end
  end
  Schedule = Data.define(:source, :due, :amount, :interval, :dismissed)

  attr_reader :rows, :days, :recurring, :remaining_days, :accounts

  def initialize(user, accounts)
    @accounts = accounts
    @settings = user.spending_preferences
    @today = Date.current
    @remaining_days = (@today.end_of_month - @today).to_i
    @rows = {}
    @recurring = []
    scope = user.transactions.visible.where(account_id: accounts.map(&:id), transaction_kind: "banking")
      .where(iso_currency_code: [ nil, "USD" ], unofficial_currency_code: nil)
      .where(transaction_date: ..@today)
    # First known posted date is a conservative proxy for the start of coverage.
    @days = scope.where(pending: false).group(:account_id).minimum(:transaction_date).transform_values do |first|
      [ (@today - first).to_i + 1, 90 ].min
    end
    history = scope.where(transaction_date: (@today - 89)..).order(:transaction_date, :id).to_a
    history.group_by(&:series_key).each_value { |series| add_series(series) }
  end

  def ready?
    accounts.any? && accounts.all? { |account| days.key?(account.id) && !account.stale? }
  end

  def category_for(entry)
    rule = @settings.dig("transactions", entry.id.to_s)
    merchant = @settings.dig("merchants", entry.merchant_key)
    rule ||= merchant if merchant && entry.id >= merchant["source"]
    return rule["category"] if rule

    label = entry.category.to_s
    return if entry.amount.negative? && label.blank?
    return if label.match?(/\A(?:INCOME|TRANSFER|INVESTMENT)|CREDIT[ _]CARD[ _]PAYMENT/i)

    label.split(" · ").first.to_s.tr("_", " ").capitalize.presence || "Uncategorized"
  end

  private

  def add_series(series)
    posted = series.reject(&:pending?)
    schedule = detect(posted)
    @recurring << schedule if schedule
    recurring_bill = schedule && !schedule.dismissed && schedule.source.amount.positive?
    series.each do |entry|
      label = category_for(entry)
      next unless label

      row = @rows[label] ||= Row.new(0, 0, 0, 0.to_d, remaining_days, [])
      row.entries << entry
      if entry.pending?
        row.pending += entry.amount if entry.transaction_date >= @today.beginning_of_month
      else
        row.posted += entry.amount if entry.transaction_date >= @today.beginning_of_month
        row.daily += entry.amount / days.fetch(entry.account_id) unless recurring_bill
      end
    end
    return unless recurring_bill

    row = @rows[category_for(schedule.source)]
    return unless row

    due = schedule.due
    while due <= @today.end_of_month
      row.bills += schedule.amount if due >= @today
      due += schedule.interval
    end
  end

  def detect(posted)
    return if posted.size < 2

    last = posted.last
    sample = posted.last(3)
    return unless sample.all? { |entry| (entry.amount - last.amount).abs <= last.amount.abs * 0.15 }

    gaps = sample.each_cons(2).map { |a, b| (b.transaction_date - a.transaction_date).to_i }
    interval = if gaps.all? { |gap| gap.in?(23..36) }
      1.month
    elsif gaps.size == 2 && gaps.all? { |gap| gap.in?(12..16) }
      14.days
    elsif gaps.size == 2 && gaps.all? { |gap| gap.in?(6..8) }
      7.days
    end
    return unless interval

    edit = @settings.dig("schedules", last.series_key) || {}
    due = last.transaction_date + interval
    if edit["due"] && Date.iso8601(edit["due"]) > last.transaction_date
      due = Date.iso8601(edit["due"])
    end
    Schedule.new(last, due, edit.fetch("amount", last.amount.abs).to_d, interval, edit["dismissed"])
  end
end
