require "rails/engine"
require "lograge"
require "denkungsart/production/basic_auth"
require "denkungsart/production/error_subscriber"
require "denkungsart/production/report_exception_handler"

module Denkungsart
  module Production
    class Engine < ::Rails::Engine
      initializer "denkungsart-production.setup-lograge" do |app|
        app.config.lograge.enabled = true
        app.config.lograge.custom_options = lambda do |event|
          info = {
            # ActionCable's events have no params. Lograge would log their data instead, which isn't filtered.
            params: event.payload[:params].to_h.except("controller", "action", "format")
          }
          info.merge!(event.payload[:custom]) if event.payload[:custom]
          info
        end
        app.config.lograge.custom_payload do |controller|
          {
            uid: controller.current_user.try(:id) || :guest
          }
        end
      end

      initializer "denkungsart-production.basic_auth" do |app|
        if Denkungsart::Production.basic_auth_user && Denkungsart::Production.basic_auth_password
          app.config.middleware.use(Denkungsart::Production::BasicAuth)
        end
      end

      initializer "denkungsart-production.handled_errors_report" do
        # The default reporter passes errors to `Rails.error` itself, so forwarding them to it would loop.
        unless Denkungsart::Production.report_exception.equal?(REPORT_TO_RAILS)
          Rails.error.subscribe(ErrorSubscriber.new)
        end
      end

      initializer "denkungsart-production.i18n_report" do
        I18n.exception_handler = ReportExceptionHandler.new
      end

      initializer "denkungsart-production.unpermitted_parameters_report", before: "action_controller.parameters_config" do |app|
        app.config.action_controller.action_on_unpermitted_parameters = :log
        ActiveSupport::Notifications.subscribe "unpermitted_parameters.action_controller" do |_name, _start, _finish, _id, payload|
          Denkungsart::Production.report_exception.call(:error, "Unpermitted Parameters", payload)
        end
      end

      initializer "denkungsart-production.deprecation_report", before: "active_support.deprecation_behavior" do |app|
        app.config.active_support.deprecation = :notify

        ActiveSupport::Notifications.subscribe(/\Adeprecation\./) do |_name, _start, _finish, _id, payload|
          # Leave out the "(called from ...)" suffix, which the backtrace shows,
          # so that the message names the deprecation regardless of its caller.
          error = DeprecationWarning.new(payload[:message].sub(/ \(called from .+\)\z/, ""))
          error.set_backtrace(payload[:callstack].map(&:to_s))
          Denkungsart::Production.report_exception.call(:error, error, payload.except(:message, :callstack))
        end
      end

      initializer "denkungsart-production.disable_rack_timeout_logging" do
        Rack::Timeout::Logger.disable if defined?(Rack::Timeout::Logger)
      end
    end
  end
end
