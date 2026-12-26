require "test_helper"

class ErrorSubscriberTest < Minitest::Test
  def setup
    @original_report_exception = Denkungsart::Production.report_exception
    @original_error_reporter = ActiveSupport.error_reporter
    ActiveSupport.error_reporter = ActiveSupport::ErrorReporter.new
    @reports = []
  end

  def teardown
    Denkungsart::Production.report_exception = @original_report_exception
    ActiveSupport.error_reporter = @original_error_reporter
    ActiveSupport::ExecutionContext.clear
  end

  def test_forwards_handled_errors_without_the_running_controller_and_job
    use_own_reporter
    ActiveSupport::ExecutionContext.set(controller: Object.new, job: Object.new)
    error = StandardError.new("Template failed")

    Rails.error.report(error, severity: :error, context: { path: "about" })

    assert_equal [[:error, error, { path: "about" }]], @reports
  end

  def test_leaves_out_unhandled_errors_and_cache_failures
    use_own_reporter

    Rails.error.report(StandardError.new("Unhandled"), handled: false)
    Rails.error.report(StandardError.new("Redis is down"), source: "redis_cache_store.active_support")

    assert_empty @reports
  end

  def test_does_not_forward_errors_to_the_default_reporter
    run_initializer
    subscriber = Class.new do
      define_method(:initialize) { |reports| @reports = reports }
      define_method(:report) { |error, **| @reports << error.message }
    end
    Rails.error.subscribe(subscriber.new(@reports))

    Denkungsart::Production.report_exception.call(:error, "Unpermitted Parameters")

    assert_equal ["Unpermitted Parameters"], @reports
  end

  private
    def use_own_reporter
      Denkungsart::Production.report_exception = ->(*report) { @reports << report }
      run_initializer
    end

    def run_initializer
      Denkungsart::Production::Engine.initializers.find { |candidate|
        candidate.name == "denkungsart-production.handled_errors_report"
      }.run(nil)
    end
end
