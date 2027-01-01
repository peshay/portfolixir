defmodule Portfolixir.Catalog.LogoFetch do
  @moduledoc """
  The journal image of one request for a logo whose address someone gave
  (#1501; ADR-0017, amendment of 2027-01-01): the security it is for and the
  host it goes to.

  Of the address it holds the host alone, never the path or the query: either
  can carry a credential, and the journal keeps what it is given for good.

  A plain struct rather than a schema: no table holds it. It is serialized
  into the journal before the request leaves
  (`Portfolixir.Catalog.record_logo_fetch/3`) and matched by
  `Portfolixir.Derived.BlastRadius`, which answers that it moves no figure.
  """

  @enforce_keys [:security_id, :host]
  defstruct [:security_id, :host]

  @type t :: %__MODULE__{security_id: integer(), host: String.t()}
end
