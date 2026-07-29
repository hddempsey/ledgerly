module InsightRunsHelper
  ALLOWED_TAGS = %w[p br strong em ul ol li h1 h2 h3 h4 blockquote code pre table thead tbody tr th td].freeze

  def safe_model_markdown(markdown)
    html = Commonmarker.to_html(markdown.to_s, options: { extension: { table: true, strikethrough: true } })
    sanitize(html, tags: ALLOWED_TAGS, attributes: [])
  end
end
