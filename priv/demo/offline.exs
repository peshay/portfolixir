# Stops a demo seed that would call out (#963): every script here evaluates
# this one before its first read or write.
#
# `mix run` boots the application, whose development configuration starts logo
# discovery and the quote and FX sync, and every security a seed imports or
# creates would queue a logo lookup and a quote backfill.
# `PORTFOLIXIR_BACKGROUND_FETCH=off` leaves all of them off from boot, so the
# seeded instance does not depend on any provider and no demo name leaves the
# machine.
background_fetch = [
  Application.get_env(:portfolixir, :enable_logo_discovery, false),
  :portfolixir
  |> Application.get_env(Portfolixir.Catalog.QuoteSync, [])
  |> Keyword.get(:enabled?, false),
  :portfolixir
  |> Application.get_env(Portfolixir.Fx.RateSync, [])
  |> Keyword.get(:enabled?, false)
]

if Enum.any?(background_fetch) do
  raise "a demo seed makes no outbound calls: run it with " <>
          "PORTFOLIXIR_BACKGROUND_FETCH=off (priv/demo/README.md)"
end
