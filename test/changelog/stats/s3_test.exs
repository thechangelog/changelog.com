defmodule Changelog.Stats.S3Test do
  use ExUnit.Case

  import Mock

  alias Changelog.Stats.S3

  # answers the list request with two keys and counts each file request
  defp fake_request(%{http_method: :get, path: path}, _config) do
    if path in ["", "/"] do
      %{body: %{is_truncated: "false", contents: [%{key: "one.log"}, %{key: "two.log"}]}}
    else
      %{body: "contents of #{path}"}
    end
  end

  test "stream_logs/2 downloads nothing but the list until it is read" do
    with_mock(ExAws, request!: &fake_request/2) do
      stream = S3.stream_logs("feeds", ~D[2026-12-27])
      assert_called_exactly(ExAws.request!(:_, :_), 1)

      assert Enum.to_list(stream) == ["contents of one.log", "contents of two.log"]
    end
  end

  test "get_logs/2 returns every log" do
    with_mock(ExAws, request!: &fake_request/2) do
      assert S3.get_logs("feeds", ~D[2026-12-27]) == ["contents of one.log", "contents of two.log"]
    end
  end
end
