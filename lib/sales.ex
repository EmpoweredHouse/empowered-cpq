defmodule Sales do
  @moduledoc """
  The sales domain configures and prices quotes and hands accepted orders to field service.
  """
  use Boundary,
    deps: [],
    exports: [Access, Catalog, Clock, LogRedaction, People, Quoting]
end
