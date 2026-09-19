defmodule CheckMyFeed.Rules.AppleCategories do
  @moduledoc """
  The Apple Podcasts category taxonomy (top-level category => subcategories),
  from https://podcasters.apple.com/support/1691-apple-podcasts-categories.

  Sports lists both the spellings Apple shows in its UI and the older
  `Football`/`Soccer` values, since feeds use either.
  """

  @categories %{
    "Arts" => ["Books", "Design", "Fashion & Beauty", "Food", "Performing Arts", "Visual Arts"],
    "Business" => [
      "Careers",
      "Entrepreneurship",
      "Investing",
      "Management",
      "Marketing",
      "Non-Profit"
    ],
    "Comedy" => ["Comedy Interviews", "Improv", "Stand-Up"],
    "Education" => ["Courses", "How To", "Language Learning", "Self-Improvement"],
    "Fiction" => ["Comedy Fiction", "Drama", "Science Fiction"],
    "Government" => [],
    "History" => [],
    "Health & Fitness" => [
      "Alternative Health",
      "Fitness",
      "Medicine",
      "Mental Health",
      "Nutrition",
      "Sexuality"
    ],
    "Kids & Family" => ["Education for Kids", "Parenting", "Pets & Animals", "Stories for Kids"],
    "Leisure" => [
      "Animation & Manga",
      "Automotive",
      "Aviation",
      "Crafts",
      "Games",
      "Hobbies",
      "Home & Garden",
      "Video Games"
    ],
    "Music" => ["Music Commentary", "Music History", "Music Interviews"],
    "News" => [
      "Business News",
      "Daily News",
      "Entertainment News",
      "News Commentary",
      "Politics",
      "Sports News",
      "Tech News"
    ],
    "Religion & Spirituality" => [
      "Buddhism",
      "Christianity",
      "Hinduism",
      "Islam",
      "Judaism",
      "Religion",
      "Spirituality"
    ],
    "Science" => [
      "Astronomy",
      "Chemistry",
      "Earth Sciences",
      "Life Sciences",
      "Mathematics",
      "Natural Sciences",
      "Nature",
      "Physics",
      "Social Sciences"
    ],
    "Society & Culture" => [
      "Documentary",
      "Personal Journals",
      "Philosophy",
      "Places & Travel",
      "Relationships"
    ],
    "Sports" => [
      "Baseball",
      "Basketball",
      "Cricket",
      "Fantasy Sports",
      "American Football",
      "Football",
      "Golf",
      "Hockey",
      "Rugby",
      "Running",
      "Football (Soccer)",
      "Soccer",
      "Swimming",
      "Tennis",
      "Volleyball",
      "Wilderness",
      "Wrestling"
    ],
    "Technology" => [],
    "True Crime" => [],
    "TV & Film" => [
      "After Shows",
      "Film History",
      "Film Interviews",
      "Film Reviews",
      "TV Reviews"
    ]
  }

  def all, do: @categories
end
