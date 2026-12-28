defmodule Changelog.ObanWorkers.FeedStatsProcessorTest do
  use Changelog.SchemaCase
  use Oban.Testing, repo: Changelog.Repo

  import Mock

  alias Changelog.{Feed, FeedStat, Podcast, Repo, Stats}
  alias Changelog.ObanWorkers.FeedStatsProcessor

  defp log_fixtures(date) do
    file_dir = "#{fixtures_path()}/logs/feeds/#{date}"
    {:ok, files} = File.ls(file_dir)
    Enum.map(files, fn file -> File.read!("#{file_dir}/#{file}") end)
  end

  defp log_line(url, user_agent) do
    Jason.encode!(%{"url" => url, "request_user_agent" => user_agent, "client_ip" => "192.0.2.1"})
  end

  describe "perform/1" do
    setup_with_mocks([
      {Stats.S3, [], [stream_logs: fn "feeds", date -> log_fixtures(date) end]}
    ]) do
      :ok
    end

    test "it processes known logs from 2024-08-09" do
      gotime = insert(:podcast, slug: "gotime")
      jsparty = insert(:podcast, slug: "jsparty")
      feed = insert(:feed, slug: "A1D5691802E8D20DEA94C6E9821AFBB2")

      :ok = perform_job(FeedStatsProcessor, %{"date" => "2024-08-09"})

      assert Repo.count(Ecto.assoc(gotime, :feed_stats)) == 1
      assert Repo.count(Ecto.assoc(jsparty, :feed_stats)) == 1
      assert Repo.count(Ecto.assoc(feed, :feed_stats)) == 1
      assert Repo.count(FeedStat.on_date("2024-08-09")) == 3

      assert Repo.get(Podcast, gotime.id).subscribers == %{"Feedly" => 540, "Overcast feed parser" => 3040}
      assert Repo.get(Feed, feed.id).agents == ["Pocket Casts"]
    end

    test "it updates a date that was already processed" do
      gotime = insert(:podcast, slug: "gotime")

      :ok = perform_job(FeedStatsProcessor, %{"date" => "2024-08-09"})
      before = Repo.one(Ecto.assoc(gotime, :feed_stats))

      :ok = perform_job(FeedStatsProcessor, %{"date" => "2024-08-09"})
      assert Repo.one(Ecto.assoc(gotime, :feed_stats)).agents == before.agents
    end
  end

  describe "perform/1 counting" do
    test "it counts requests across files, ignoring query strings and blank lines" do
      podcast = insert(:podcast, slug: "podcast")
      feed = insert(:feed, slug: "abc123")
      quiet = insert(:podcast, slug: "gotime")
      overcast = "Overcast/3.0 (+http://overcast.fm/; iOS podcast app)"

      logs = [
        log_line("/podcast/feed", overcast) <> "\n\n" <> log_line("/podcast/feed?a=1", overcast) <> "\n",
        "",
        log_line("/podcast/feed", overcast) <> "\n" <> log_line("/feeds/abc123", "AntennaPod/3.4.1")
      ]

      with_mock(Stats.S3, stream_logs: fn "feeds", ~D[2026-12-27] -> Stream.map(logs, & &1) end) do
        :ok = perform_job(FeedStatsProcessor, %{"date" => "2026-12-27"})
      end

      assert %{"Overcast" => %{"requests" => 3, "raw" => ^overcast, "type" => "app"}} =
               Repo.one(Ecto.assoc(podcast, :feed_stats)).agents

      assert %{"AntennaPod" => %{"requests" => 1}} = Repo.one(Ecto.assoc(feed, :feed_stats)).agents
      assert Repo.count(Ecto.assoc(quiet, :feed_stats)) == 0
    end
  end
end
