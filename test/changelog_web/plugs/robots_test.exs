defmodule ChangelogWeb.RobotsTest do
  use ChangelogWeb.ConnCase

  alias ChangelogWeb.Plug.Robots

  def build_conn_with_host_and_path(host, path) do
    conn = build_conn(:get, path)
    %Plug.Conn{conn | host: host}
  end

  test "response for changelog.com" do
    conn =
      build_conn_with_host_and_path("changelog.com", "/robots.txt")
      |> Robots.call([])

    assert String.contains?(conn.resp_body, "sitemap")
    assert conn.halted
  end

  test "response for cdn.changelog.com" do
    conn =
      build_conn_with_host_and_path("cdn.changelog.com", "/robots.txt")
      |> Robots.call([])

    assert String.contains?(conn.resp_body, "allow: /images/")
    assert conn.halted
  end

  test "response for 21.changelog.com" do
    conn =
      build_conn_with_host_and_path("21.changelog.com", "/robots.txt")
      |> Robots.call([])

    assert String.contains?(conn.resp_body, "disallow: /")
    assert conn.halted
  end

  test "full request through the CDN allows crawling" do
    conn =
      build_conn_with_host_and_path("origin.fly.dev", "/robots.txt")
      |> put_req_header("x-backend-app", "true")
      |> get("/robots.txt")

    assert conn.resp_body =~ "sitemap: https://changelog.com/sitemap.xml"
    refute conn.resp_body =~ ~r{^disallow: /$}m
  end

  test "full request made directly to the origin blocks crawling" do
    conn = build_conn_with_host_and_path("origin.fly.dev", "/robots.txt") |> get("/robots.txt")

    assert conn.resp_body =~ ~r{^disallow: /$}m
  end

  test "no-op for other paths" do
    conn =
      build_conn_with_host_and_path("changelog.com", "/roboooooots.txt")
      |> Robots.call([])

    assert conn.resp_body == nil
    refute conn.halted
  end
end
