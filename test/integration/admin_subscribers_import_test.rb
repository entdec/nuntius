# frozen_string_literal: true

require "test_helper"

# A list's Import goes by config.subscribers_import: arcie-rails' (:arcie), Nuntius' own (true), or none (false)
class AdminSubscribersImportTest < ActionDispatch::IntegrationTest
  setup do
    @original_config = Nuntius.config.subscribers_import
    @original_definitions = Nuntius::Subscriber.arcie_definitions
    @registry = Arcie::Rails.send(:registry)
    @registered = @registry.key?(Nuntius::Subscriber::ARCIE_RESOURCE)
    @registered_value = @registry[Nuntius::Subscriber::ARCIE_RESOURCE]
    @list = Nuntius::List.create!(name: "Members", slug: "members", account: accounts(:one))
  end

  teardown do
    Nuntius.config.subscribers_import = @original_config
    Nuntius::Subscriber.arcie_definitions = @original_definitions
    if @registered
      @registry[Nuntius::Subscriber::ARCIE_RESOURCE] = @registered_value
    else
      @registry.delete(Nuntius::Subscriber::ARCIE_RESOURCE)
    end
  end

  def with_arcie
    Nuntius.config.subscribers_import = :arcie
    Nuntius::Subscriber.declare_arcie_importer
  end

  def import_link
    get "/nuntius/admin/lists/#{@list.id}/edit"
    assert_response :success
    css_select("a[href^='/arcie/imports/new?']").first
  end

  test "with :arcie the list's Import opens arcie for the list" do
    with_arcie
    link = import_link

    assert link, "the Import action links to arcie"
    params = Rack::Utils.parse_query(URI.parse(link["href"]).query)
    assert_equal @list, GlobalID::Locator.locate_signed(params["target"], for: "arcie")
    assert_equal "subscriber-list", params["resource"]
  end

  test "arcie's import is taken as a string too" do
    Nuntius.config.subscribers_import = "arcie"
    assert_equal :arcie, Nuntius.config.subscribers_import
    Nuntius::Subscriber.declare_arcie_importer

    assert import_link, "the Import action links to arcie"
    get "/nuntius/admin/lists/#{@list.id}/subscribers/import"
    assert_response :not_found

    Nuntius.config.subscribers_import = "true"
    assert_equal true, Nuntius.config.subscribers_import
    Nuntius.config.subscribers_import = "false"
    assert_equal false, Nuntius.config.subscribers_import
  end

  test "without arcie mounted as arcie the list has no Import, rather than failing" do
    Nuntius.config.subscribers_import = :arcie
    view = ActionView::Base.empty.extend(Nuntius::ApplicationHelper)
    view.define_singleton_method(:nuntius_action) { |*args, **| args }
    view.define_singleton_method(:nuntius_icon) { |*| nil }

    assert_not view.respond_to?(:arcie)
    assert_nil view.nuntius_import_subscribers_action(@list)
  end

  test "with :arcie Nuntius's own import isn't there" do
    with_arcie

    get "/nuntius/admin/lists/#{@list.id}/subscribers/import"

    assert_response :not_found
  end

  test "with true the Import is Nuntius's own" do
    Nuntius.config.subscribers_import = true

    get "/nuntius/admin/lists/#{@list.id}/edit"

    assert_select "a[href='/nuntius/admin/lists/#{@list.id}/subscribers/import']"
    assert_select "a[href^='/arcie/imports/new?']", count: 0
  end

  test "with false there's no Import" do
    Nuntius.config.subscribers_import = false

    get "/nuntius/admin/lists/#{@list.id}/edit"

    assert_response :success
    assert_select "a[href*='subscribers/import']", count: 0
    assert_select "a[href^='/arcie/imports/new?']", count: 0
  end

  test "arcie opened from the link finds the list, and another account's list isn't found" do
    with_arcie

    get import_link["href"]
    assert_response :success

    # A signed list id says nothing about the account, so another account's list is the case of a link opened
    # in another account
    other_list = Nuntius::List.create!(name: "Theirs", slug: "theirs", account: Account.create!(name: "other"))
    get "/arcie/imports/new", params: {resource: "subscriber-list", target: other_list.to_sgid(for: "arcie").to_s}
    assert_response :not_found
  end
end
