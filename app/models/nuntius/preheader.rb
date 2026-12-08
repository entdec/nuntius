# frozen_string_literal: true

module Nuntius
  # What an inbox shows after the subject (the preheader) for an email without preview text of its own: the start of
  # its own content, rather than its layout's first line ("Bekijk deze e-mail in je browser"), hidden at the top of its
  # body. An email with preview text (mj-preview's hidden div at the top of its body) keeps it.
  #
  #   Preheader.add(html)               # a designed email: its content between nuntius:content's markers
  #   Preheader.add(html, content_html) # an email on an old layout: its template's own HTML
  module Preheader
    LENGTH = 140
    CONTENT = %r{<!-- nuntius:content -->(.*?)<!-- /nuntius:content -->}m
    # After the text, so that an inbox doesn't go on with what follows it in the body
    PADDING = "&#847;&zwnj;&nbsp;" * 30

    module_function

    def add(html, content = nil)
      return html if html.blank? || preheader?(html)

      text = text_of(content || html[CONTENT, 1])
      return html if text.blank?

      hidden = %(<div style="display:none;font-size:1px;line-height:1px;max-height:0;max-width:0;opacity:0;overflow:hidden;mso-hide:all;">#{ERB::Util.html_escape(text)}#{PADDING}</div>)
      html.match?(/<body[^>]*>/i) ? html.sub(/<body[^>]*>/i) { "#{it}#{hidden}" } : "#{hidden}#{html}"
    end

    # Its text, on one line, at most LENGTH characters, cut at a word
    def text_of(html)
      # A space after each block, so that paragraphs don't run together
      fragment = Nokogiri::HTML5.fragment(html.to_s.gsub(%r{</(?:p|div|h[1-6]|li|td|th|tr|table)>|<br\s*/?>}i) { "#{it} " })
      fragment.css("style, script, title").remove
      text = fragment.text.gsub(/[[:space:]]+/, " ").strip
      return text if text.length <= LENGTH

      text[0, LENGTH].sub(/\s+\S*\z/, "") + "…"
    end

    # Whether it has a preheader already: a hidden div first thing in its body
    def preheader?(html)
      html.match?(/<body[^>]*>\s*<div[^>]*style="[^"]*display:\s*none/i)
    end
  end
end
