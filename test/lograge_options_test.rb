require "test_helper"

class LogrageOptionsTest < Minitest::Test
  def setup
    @original_custom_options = Lograge.class_variable_get(:@@custom_options)
    @original_formatter = Lograge.formatter
    @original_logger = Lograge.logger
    @original_log_level = Lograge.log_level

    @output = StringIO.new
    Lograge.logger = Logger.new(@output)
    Lograge.log_level = :info
    Lograge.formatter = ->(data) { @data = data }
    Lograge.custom_options = custom_options
  end

  def teardown
    Lograge.custom_options = @original_custom_options
    Lograge.formatter = @original_formatter
    Lograge.logger = @original_logger
    Lograge.log_level = @original_log_level
  end

  def test_logs_request_params_without_the_routing_ones
    event = event("process_action.action_controller", params: { "controller" => "posts", "action" => "show", "format" => "html", "id" => "1" })

    assert_equal({ params: { "id" => "1" } }, custom_options.call(event))
  end

  def test_logs_action_cable_subscriptions_which_have_no_params
    Lograge::LogSubscribers::ActionCable.new.subscribe(event("subscribe.action_cable", channel_class: "PostsChannel", action: "subscribe"))

    assert_equal "PostsChannel", @data[:controller]
    assert_equal({}, @data[:params])
  end

  def test_leaves_out_unfiltered_action_cable_connection_params
    Lograge::LogSubscribers::ActionCable.new.connect(event("connect.action_cable", connection_class: "Connection", action: "connect", data: { "token" => "secret" }))

    assert_equal "Connection", @data[:controller]
    assert_equal({}, @data[:params])
  end

  private
    def event(name, payload)
      ActiveSupport::Notifications::Event.new(name, Time.now, Time.now, "1", payload)
    end

    def custom_options
      lograge_config = Lograge::OrderedOptions.new
      app = Struct.new(:config).new(Struct.new(:lograge).new(lograge_config))
      initializer = Denkungsart::Production::Engine.initializers.find { |candidate| candidate.name == "denkungsart-production.setup-lograge" }
      initializer.run(app)

      lograge_config.custom_options
    end
end
