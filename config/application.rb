require_relative "boot"

require "rails"
# Pick only the frameworks we actually use. Active Record, Action Mailer,
# Action Mailbox, Action Text, Active Storage, and Action Cable are
# intentionally omitted because the Weather Forecaster has no persistent
# state, no inbound email, no rich text, no file uploads, and no realtime
# channels.
require "active_model/railtie"
require "active_job/railtie"
require "action_controller/railtie"
require "action_view/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module WeatherForecaster
  class Application < Rails::Application
    # Initialize configuration defaults for the originally generated Rails version.
    config.load_defaults 8.1

    # `lib` subdirectories that should not be reloaded or eager loaded.
    config.autoload_lib(ignore: %w[assets tasks])

    # Don't generate system test files.
    config.generators.system_tests = nil
  end
end
