# frozen_string_literal: true

def slice(event:, **_)
  items = event['Items']
  size  = event['Size']

  items.each_slice(size).to_a
end
