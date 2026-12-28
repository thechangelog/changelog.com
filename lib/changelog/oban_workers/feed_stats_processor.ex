defmodule Changelog.ObanWorkers.FeedStatsProcessor do
  use Oban.Worker, queue: :scheduled, unique: [period: 1200]

  alias Changelog.{AgentKit, ListKit, UrlKit}
  alias Changelog.{Feed, FeedStat, Podcast, Repo}
  alias Changelog.Stats.{S3}
  alias Ecto.Changeset

  require Logger

  @impl Oban.Worker
  def timeout(_job), do: 12_000_000

  @impl Oban.Worker
  def perform(%Job{args: %{"date" => date}}) do
    date = Date.from_iso8601!(date)
    counts = count_requests(date)

    for feed <- Repo.all(Feed) do
      process_feed(feed, date, counts)
      Feed.update_agents(feed)
    end

    for podcast <- Repo.all(Podcast) do
      process_podcast(podcast, date, counts)
      Podcast.update_subscribers(podcast)
    end

    :ok
  end

  def perform(_job) do
    yesterday = Date.add(Date.utc_today(), -1)
    perform(%Job{args: %{"date" => Date.to_string(yesterday)}})
  end

  defp process_feed(feed, date, counts) do
    url = "/feeds/#{feed.slug}"
    agents = get_unique_agents_map(counts, url)

    if Enum.any?(agents) do
      stat =
        case Repo.get_by(Ecto.assoc(feed, :feed_stats), date: date) do
          nil -> %FeedStat{feed_id: feed.id, date: date}
          found -> found
        end

      stat = Changeset.change(stat, %{agents: agents})

      Repo.insert_or_update(stat)
    end
  end

  defp process_podcast(podcast, date, counts) do
    slug =
      case podcast.slug do
        "backstage" -> "master"
        "interviews" -> "podcast"
        other -> other
      end

    url = "/#{slug}/feed"
    agents = get_unique_agents_map(counts, url)

    if Enum.any?(agents) do
      stat =
        case Repo.get_by(Ecto.assoc(podcast, :feed_stats), date: date) do
          nil -> %FeedStat{podcast_id: podcast.id, date: date}
          found -> found
        end

      stat = Changeset.change(stat, %{agents: agents})

      Repo.insert_or_update(stat)
    end
  end

  # returns a map where the unique agents are the keys and the values
  # are the number of requests the agent made
  defp get_unique_agents_map(counts, url) do
    counts
    |> Map.get(url, %{})
    |> Enum.map(fn {ua, requests} ->
      agent = AgentKit.identify(ua)
      {agent.name, %{type: agent.type, requests: requests, raw: ua}}
    end)
    |> Enum.into(%{})
  end

  # returns a map where the unique feed URLs are keys and the values are maps
  # of user agent => number of requests. A day of decoded logs doesn't fit in
  # memory, so only the counts are kept while going through the log files
  defp count_requests(date) do
    "feeds"
    |> S3.stream_logs(date)
    |> Enum.reduce(%{}, &count_log/2)
  end

  defp count_log(log, counts) do
    log
    |> String.split("\n")
    |> ListKit.compact()
    |> Enum.reduce(counts, fn line, counts ->
      # copy strings, otherwise each one we keep holds on to its whole log file
      request = Jason.decode!(line, strings: :copy)
      url = request |> Map.get("url") |> UrlKit.sans_query()
      ua = Map.get(request, "request_user_agent")

      Map.update(counts, url, %{ua => 1}, fn agents ->
        Map.update(agents, ua, 1, &(&1 + 1))
      end)
    end)
  end
end
