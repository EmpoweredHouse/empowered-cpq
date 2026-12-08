defmodule Sales.Mocks do
  @moduledoc """
  The mocks of the application's behaviours, each named in `config/test.exs` where its behaviour's
  `current/0` reads, and what the test cases stub them with (docs/elixir.md, TESTING.md).

  A test expects the calls it is about in `mock_<function>` helpers of its own file.
  """

  Hammox.defmock(Sales.ClockMock, for: Sales.Clock)

  Hammox.defmock(Sales.AccessMock, for: Sales.Access)

  Hammox.defmock(Sales.InquiryReaderMock, for: Sales.InquiryReader)

  Hammox.defmock(Sales.FieldServiceMock, for: Sales.FieldService)

  Hammox.defmock(Sales.PeopleMock, for: Sales.People)

  @doc """
  Sets Mox's mode from the test, private when it is `async` and global otherwise, so that a page's
  or a task's process sees the mocks; checks at its end that every call it expected was made; and
  stubs each mock with its default.
  """
  @spec setup_mocks(map()) :: :ok
  def setup_mocks(tags) do
    Hammox.set_mox_from_context(tags)
    Hammox.verify_on_exit!(tags)
    Hammox.stub_with(Sales.ClockMock, Sales.ClockImpl)
    # The phrase reader reaches nothing outside the application, so it is every test's reader
    # until a test expects the reader to answer otherwise.
    Hammox.stub_with(Sales.InquiryReaderMock, Sales.InquiryReaderImpl)
    # The real names, over the people `config/test.exs` gives the development directory, until a
    # test expects EHOS to answer otherwise.
    Hammox.stub_with(Sales.PeopleMock, Sales.PeopleImpl)
    :ok
  end
end
