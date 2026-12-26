module Denkungsart
  module Production
    # Forwards handled errors passed to `Rails.error` to the app's `report_exception`. Unhandled ones are left out, as
    # error trackers capture them by themselves.
    class ErrorSubscriber
      # Cache stores report every failed command, e.g. while Redis restarts.
      IGNORED_SOURCES = /_cache_store\.active_support\z/

      def report(error, handled:, severity:, context:, source: nil)
        return if !handled || IGNORED_SOURCES.match?(source)

        # Rails adds the running controller and job, which can't be serialized.
        Denkungsart::Production.report_exception.call(severity, error, context.except(:controller, :job))
      end
    end
  end
end
