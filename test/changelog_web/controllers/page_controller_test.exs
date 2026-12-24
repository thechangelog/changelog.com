defmodule ChangelogWeb.PageControllerTest do
  use ChangelogWeb.ConnCase

  test "static pages all render", %{conn: conn} do
    Enum.each(
      [
        "/about",
        "/contact",
        "/films",
        "/community",
        "/nightly",
        "/manifest.json"
      ],
      fn route ->
        conn = get(conn, route)
        assert conn.status == 200
      end
    )
  end

  test "the homepage lists recent episodes without the shows section", %{conn: conn} do
    podcast = insert(:podcast, name: "The Changelog", slug: "podcast")
    episode = insert(:published_episode, podcast: podcast)

    html = conn |> get("/") |> html_response(200)

    assert html =~ "Recent Episodes"
    assert html =~ episode.title
    refute html =~ "show_list"
  end

  test "the podcasts page keeps the shows section", %{conn: conn} do
    assert conn |> get("/podcasts") |> html_response(200) =~ "show_list"
  end

  test "the menus do not link to news, and nothing links to news submission", %{conn: conn} do
    html = conn |> get("/") |> html_response(200)
    [menus, _page] = String.split(html, "<main", parts: 2)

    assert menus =~ "header-nav"
    assert menus =~ "mobile_nav"
    assert menus =~ ~s(href="/community")
    refute menus =~ ~s(href="/news")
    refute html =~ ~s(href="/news/submit")
  end

  test "the community page links to Zulip without promising access", %{conn: conn} do
    html = conn |> get("/community") |> html_response(200)

    zulip_url = Application.get_env(:changelog, :zulip_url)

    [_intro, chat_section] = String.split(html, "Where the community hangs", parts: 2)
    [chat_copy, _quote] = String.split(chat_section, "<blockquote", parts: 2)

    assert chat_copy =~ "invite-only"
    assert chat_copy =~ ~s(href="#{zulip_url}")
    refute chat_copy =~ ~s(href="/join")
    refute html =~ "access to our Zulip"
  end

  describe "guest" do
    test "it falls back to The Changelog with no slug", %{conn: conn} do
      changelog = insert(:podcast, name: "The Changelog", slug: "podcast")
      conn = get(conn, "/guest")
      assert html_response(conn, 200) =~ changelog.name
    end

    test "it uses the provided Podcast slug", %{conn: conn} do
      rfc = insert(:podcast, name: "Request For Commits", slug: "rfc")
      conn = get(conn, "/guest/rfc")
      assert html_response(conn, 200) =~ rfc.name
    end
  end

  describe "plusplus" do
    test "it redirects to supercast from /++", %{conn: conn} do
      conn = get(conn, "/++")
      assert redirected_to(conn) == Application.get_env(:changelog, :plusplus_url)
    end

    test "it redirects to supercast from /plusplus", %{conn: conn} do
      conn = get(conn, "/plusplus")
      assert redirected_to(conn) == Application.get_env(:changelog, :plusplus_url)
    end
  end
end
