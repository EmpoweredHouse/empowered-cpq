defmodule KestrowSalesWeb.FormatTest do
  use ExUnit.Case, async: true

  alias KestrowSalesWeb.{Dashboard, Format}

  # 23:30 UTC on Tuesday 1 June 2027 is 00:30 on Wednesday 2 June in London, in summer time; the
  # same hour in December is London's 23:30, Greenwich time.
  @summer_night ~U[2027-06-01 23:30:00Z]
  @winter_night ~U[2026-12-01 23:30:00Z]

  test "a time and its day are London's, an hour ahead of UTC in summer" do
    assert {Format.time(@summer_night), Format.day(@summer_night), Format.short(@summer_night)} ==
             {"00:30", "Wed 2 Jun", "2 Jun"}

    assert {Format.time(@winter_night), Format.day(@winter_night)} == {"23:30", "Tue 1 Dec"}
  end

  test "a time is today's by London's day, not UTC's" do
    later_that_night = ~U[2027-06-02 00:10:00Z]
    the_evening_before = ~U[2027-06-01 22:50:00Z]

    assert {Format.when_(@summer_night, later_that_night),
            Format.when_(the_evening_before, later_that_night, with_time: true)} ==
             {"00:30", "1 Jun 23:50"}
  end

  test "a sent quote's days are counted by London's days" do
    # Sent at 00:30 on 2 June in London; at 23:00 that day nothing is used, and it lapses on 16
    # June, 14 days to the hour after.
    quote = %{sent_at: @summer_night, answered_at: nil}
    pill = KestrowSalesWeb.QuoteView.fourteen_day_pill(quote, ~U[2027-06-02 22:00:00Z])

    assert {pill.due, pill.text} == {"Wed 16 Jun", "14 days left"}
  end

  test "the dashboard's weeks start on London's Monday" do
    # 23:30 UTC on Sunday 6 June is 00:30 on Monday 7 June in London: its week is 7 June's.
    assert Dashboard.window(nil, ~U[2027-06-06 23:30:00Z]).from == Date.add(~D[2027-06-07], -77)
  end
end
