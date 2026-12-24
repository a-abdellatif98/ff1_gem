# frozen_string_literal: true

module FF1
  # Keeps keys out of #inspect, which consoles, logs and error reports print.
  module HiddenKeys
    def inspect
      shown = inspected_attributes.map { |name| "#{name}=#{instance_variable_get("@#{name}").inspect}" }
      "#<#{self.class} #{shown.join(' ')} (keys hidden)>"
    end
  end
end
