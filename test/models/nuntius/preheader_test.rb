# frozen_string_literal: true

require "test_helper"

module Nuntius
  # An email without preview text of its own gets the start of its own content as what an inbox shows after the subject
  class PreheaderTest < ActiveSupport::TestCase
    LAYOUT = %(<html><body style="margin:0"><p>Bekijk deze e-mail in je browser</p><!-- nuntius:content --><p>Hallo Bas,</p><p>Deze taak vervalt morgen.</p><!-- /nuntius:content --></body></html>)

    test "a designed email's content, not its layout's first line, hidden first thing in its body" do
      html = Preheader.add(LAYOUT)

      assert_match(%r{<body style="margin:0"><div style="display:none;[^"]*">Hallo Bas, Deze taak vervalt morgen\.&#847;}, html)
      assert_equal 1, html.scan("Bekijk deze e-mail").size
    end

    test "an email on an old layout: its template's own content, given" do
      html = Preheader.add("<html><body><p>Webversie</p><p>Hallo Bas</p></body></html>", "<p>Hallo <b>Bas</b></p>")

      assert_match(%r{<body><div style="display:none;[^"]*">Hallo Bas&#847;}, html)
    end

    test "one with preview text keeps it; without content or HTML, nothing changes" do
      preview = %(<html><body><div style="display:none;font-size:1px;">Eigen tekst</div><!-- nuntius:content --><p>Hallo</p><!-- /nuntius:content --></body></html>)

      assert_equal preview, Preheader.add(preview)
      assert_equal "<html><body><p>Hi</p></body></html>", Preheader.add("<html><body><p>Hi</p></body></html>")
      assert_nil Preheader.add(nil)
    end

    test "at most 140 characters, cut at a word, its markup's text escaped" do
      text = Preheader.text_of("<p>#{"woord " * 40}</p>")

      assert_operator text.length, :<=, 141
      assert text.end_with?("woord…")
      assert_includes Preheader.add("<body><!-- nuntius:content --><p>A &lt;b&gt; &amp; c</p><!-- /nuntius:content --></body>"), "A &lt;b&gt; &amp; c&#847;"
    end
  end
end
