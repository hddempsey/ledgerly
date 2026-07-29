class GrowthProjection
  Result = Data.define(:historical, :projected, :warnings)

  def initialize(accounts:, horizon_years:)
    @accounts = accounts.to_a
    @horizon_years = horizon_years.to_i.clamp(1, 20)
  end

  def call
    warnings = []
    historical = aggregate_history
    projected = project_accounts(warnings)
    warnings << "Historical lines begin with the first real snapshot collected by this app." if historical.any?
    Result.new(historical:, projected:, warnings:)
  end

  private

  def aggregate_history
    points = Hash.new(0.to_d)
    @accounts.each do |account|
      account.balance_snapshots.order(:snapshot_date).each { |snapshot| points[snapshot.snapshot_date] += snapshot.balance }
    end
    points.sort.to_h
  end

  def project_accounts(warnings)
    balances = {}
    @accounts.each do |account|
      if account.current_balance.nil?
        warnings << "#{account.display_name} has no current balance and was omitted."
        next
      end
      warnings << "#{account.display_name} has a negative starting balance." if account.current_balance.negative?
      warnings << "#{account.display_name} is stale." if account.stale?
      balances[account.id] = account.current_balance.to_d
    end
    return {} if balances.empty?

    assumptions = @accounts.index_with do |account|
      account.growth_assumption || account.build_growth_assumption
    end
    date = Date.current.end_of_month
    result = { date => balances.values.sum }
    (@horizon_years * 12).times do
      date = date.next_month
      balances.each_key do |id|
        assumption = assumptions.fetch(@accounts.find { |account| account.id == id })
        monthly_rate = (assumption.annual_return_percent.to_d / 100) / 12
        balances[id] = balances[id] * (1 + monthly_rate) + assumption.monthly_contribution.to_d
      end
      result[date] = balances.values.sum.round(2)
    end
    result
  end
end
