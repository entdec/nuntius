# frozen_string_literal: true

require "test_helper"

class AdminEmailDesignTest < ActionDispatch::IntegrationTest
  include EmailDesignHelper

  setup do
    @layout = create_layout
  end

  def template_attributes(**attributes)
    {description: "Order", klass: "Custom", event: "order#placed", transport: "mail", to: "{{ order.email }}", layout_id: @layout.id}.merge(attributes)
  end

  def editor_value(name)
    css_select("[data-controller='tess-edit']").first["data-tess-edit-#{name}-value"]
  end

  test "a campaign's name is in its editor's Inspect too, in step with its title" do
    campaign = Nuntius::Campaign.create!(name: "Spring", transport: "mail", list: nuntius_lists(:valentines), layout: @layout)

    get "/nuntius/admin/campaigns/#{campaign.id}/edit"

    assert_select "input[name='campaign[name]'][value='Spring']", 1
    assert_select "[data-tess-edit-slot='name'][data-nuntius--mirror-for-value='campaign[name]'] input#campaign_name_inspect:not([name])[value='Spring']"
  end

  test "the layout editor opens a new layout with a starting design" do
    get "/nuntius/admin/layouts/new"

    assert_response :success
    # The email kit (app/javascript/nuntius/email), one of Nuntius' kits
    assert_equal "email", editor_value("kit")
    # Its preview shows the images uploaded before it is saved
    assert_equal "/nuntius/admin/layouts/media/compile", editor_value("compile-url")
    assert_select "input[name='layout[design_json]']"
    assert_select "input[name='layout[design_mjml]']"
  end

  test "a new layout can start from one of the starting layouts" do
    get "/nuntius/admin/layouts/new", params: {start: "newsletter"}

    assert_response :success
    assert_select "a[href='/nuntius/admin/layouts/new?start=transactional']"
    document = JSON.parse(css_select("input[name='layout[design_json]']").first["value"])
    assert_equal Nuntius::Layout.starting_document("newsletter"), document
    assert_select "textarea[name='layout[description]']", text: /columns for articles/
  end

  test "a layout's description is saved, and its preview has its images and no Liquid" do
    post "/nuntius/admin/layouts", params: {layout: {name: "Newsletter", description: "For news", design_json: layout_json.to_json, design_mjml: layout_mjml(header: "NEWS {{ template.description }}")}}

    layout = Nuntius::Layout.find_by!(name: "Newsletter")
    assert_equal "For news", layout.description
    assert_includes layout.preview_html, "NEWS"
    assert_not_includes layout.preview_html, "{{"
  end

  test "saving a layout takes the design from the editor" do
    post "/nuntius/admin/layouts", params: {layout: {name: "Newsletter", design_json: layout_json.to_json, design_mjml: layout_mjml(header: "NEWS")}}

    layout = Nuntius::Layout.find_by!(name: "Newsletter")
    assert_includes layout.html, "NEWS"
  end

  test "a layout submitted with CRLF line endings, as browsers do, saves" do
    patch "/nuntius/admin/layouts/#{@layout.id}", params: {layout: {name: "ACME", design_json: layout_json.to_json, design_mjml: layout_mjml(header: "CRLF").gsub("\n", "\r\n")}}

    assert_includes @layout.reload.html, "CRLF"
    assert_not_includes @layout.mjml, "\r"
  end

  test "a layout that does not compile shows why" do
    patch "/nuntius/admin/layouts/#{@layout.id}", params: {layout: {name: "ACME", design_json: layout_json.to_json, design_mjml: "<mjml><mj-body></mj-body></mjml>"}}

    assert_select "[role='alert']", /Content block/
  end

  test "a new mail template needs a layout" do
    post "/nuntius/admin/templates", params: {template: template_attributes(layout_id: "")}

    assert_not Nuntius::Template.exists?(description: "Order")
  end

  test "a new mail template starts with the layout's example content" do
    post "/nuntius/admin/templates", params: {template: template_attributes}

    template = Nuntius::Template.find_by!(description: "Order")
    assert_includes template.html, "Example content"
    assert_includes template.html, "ACME"
  end

  test "the template editor shows the layout, locked except its own content" do
    post "/nuntius/admin/templates", params: {template: template_attributes}
    template = Nuntius::Template.find_by!(description: "Order")

    get "/nuntius/admin/templates/#{template.id}/edit"

    assert_response :success
    assert_equal Nuntius::Concerns::EmailDesigned::EDITOR_LOCK.as_json, JSON.parse(editor_value("lock"))
    document = JSON.parse(css_select("input[name='template[design_json]']").first["value"])
    assert_equal ["bheader", "bcontent"], document["children"].map { |node| node["id"] }
    assert_not_includes response.body, "template[html]"
  end

  test "saving a template takes its own content from the editor" do
    post "/nuntius/admin/templates", params: {template: template_attributes}
    template = Nuntius::Template.find_by!(description: "Order")
    design = submitted_design(@layout, text: "Your order is on its way", header: "CHANGED IN THE BROWSER")

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {description: "Order", design_json: design[:document], design_mjml: design[:mjml]}}

    template.reload
    assert_equal "Order {{ order.number }}", template.subject
    assert_includes template.html, "Your order is on its way"
    assert_not_includes template.html, "CHANGED IN THE BROWSER"
  end

  test "choosing another layout moves the template's content into it" do
    post "/nuntius/admin/templates", params: {template: template_attributes}
    template = Nuntius::Template.find_by!(description: "Order")
    other = Nuntius::Layout.create!(name: "Other", json: layout_json, mjml: layout_mjml(header: "OTHER"))

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {layout_id: other.id}}

    assert_includes template.reload.html, "OTHER"
    assert_includes template.html, "Example content"
  end

  test "an email template is edited in its editor only: its trigger and layout as slots, From, To and tracking in its root" do
    post "/nuntius/admin/templates", params: {template: template_attributes(link_tracking: "1")}
    template = Nuntius::Template.find_by!(description: "Order")

    get "/nuntius/admin/templates/#{template.id}/edit"

    assert_response :success
    assert_select "[data-tess-edit-target='slot'][data-tess-edit-slot='trigger'][hidden] select[name='template[klass]']"
    assert_select "[data-tess-edit-slot='trigger'][data-open]", count: 0
    assert_select "[data-tess-edit-target='slot'][data-tess-edit-slot='layout'] select[name='template[layout_id]'] option[selected][value='#{@layout.id}']"
    assert_select "[data-controller='tess-edit'] [data-tess-edit-slot]", count: 2
    assert_select ".nuntius-title input[name='template[description]'][value='Order']"
    assert_select "[data-tess-edit-slot='trigger'] input[type=hidden][name='template[enabled]']"
    assert_select "input[type=hidden][name='template[enabled]']", count: 1
    assert_select "input[name='template[to]'], input[name='template[from]'], input[name='template[link_tracking]']", count: 0
    assert_equal({"template" => true}, JSON.parse(editor_value("options")))
    assert_match %r{/liquidum/variables}, editor_value("variables-url")
    document = JSON.parse(css_select("input[name='template[design_json]']").first["value"])
    assert_equal({"from" => nil, "to" => "{{ order.email }}", "linkTracking" => true, "openTracking" => false}, document["data"].slice("from", "to", "linkTracking", "openTracking"))
  end

  test "a new email template opens its trigger" do
    get "/nuntius/admin/templates/new", params: {transport: "mail", layout_id: @layout.id}

    assert_select "[data-tess-edit-slot='trigger'][data-open]"
  end

  test "saving an email template takes From, To and the tracking from its editor" do
    post "/nuntius/admin/templates", params: {template: template_attributes}
    template = Nuntius::Template.find_by!(description: "Order")
    design = submitted_design(@layout, text: "Shipped", data: {"from" => "Shop <shop@example.com>", "to" => "{{ order.customer.email }}", "linkTracking" => true, "openTracking" => true})

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {description: "Order", design_json: design[:document], design_mjml: design[:mjml]}}

    template.reload
    assert_equal "Shop <shop@example.com>", template.from
    assert_equal "{{ order.customer.email }}", template.to
    assert template.link_tracking
    assert template.open_tracking
  end

  test "an email template's errors in its editor show above it" do
    post "/nuntius/admin/templates", params: {template: template_attributes}
    template = Nuntius::Template.find_by!(description: "Order")
    design = submitted_design(@layout, text: "Shipped", data: {"to" => "{% if order %}{{ order.email }}"})

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {description: "", design_json: design[:document], design_mjml: design[:mjml]}}

    assert_response :unprocessable_entity
    assert_select "[role='alert']", /To/
    assert_select ".nuntius-title + [role='alert'], [role='alert']", /Description/
  end

  test "a template with an old layout keeps its old fields" do
    template = Nuntius::Template.create!(template_attributes(layout_id: nil, old_layout: nuntius_old_layouts(:one), subject: "Hi", html: "<h1>Hello</h1>"))

    get "/nuntius/admin/templates/#{template.id}/edit"

    assert_response :success
    assert_select "[data-controller='tess-edit']", count: 0
    assert_includes response.body, "template[html]"
  end

  test "the campaign editor shows the layout, locked except its own content" do
    list = nuntius_lists(:valentines)
    list.update_column(:slug, "valentines")
    post "/nuntius/admin/campaigns", params: {campaign: {name: "Spring", transport: "mail", layout_id: @layout.id, list_id: list.id}}
    campaign = Nuntius::Campaign.find_by!(name: "Spring")

    get "/nuntius/admin/campaigns/#{campaign.id}/edit"

    assert_response :success
    assert_includes campaign.html, "Example content"
    assert_equal Nuntius::Concerns::EmailDesigned::EDITOR_LOCK.as_json, JSON.parse(editor_value("lock"))
    assert_equal({"campaign" => true}, JSON.parse(editor_value("options")))
    assert_select ".nuntius-title input[name='campaign[name]'][value='Spring']"
    assert_select "[data-controller='tess-edit'] [data-tess-edit-slot='trigger'] [name='campaign[publish_at]']"
    assert_select "[data-controller='tess-edit'] [data-tess-edit-slot='audience'] select[name='campaign[list_id]'] option[selected][value='#{list.id}']"
    assert_select "[data-controller='tess-edit'] [data-tess-edit-slot='audience'] [name^='campaign[conditions]']"
    assert_select "[data-controller='tess-edit'] [data-tess-edit-slot='layout'] select[name='campaign[layout_id]']"
    assert_select "[name='campaign[transport]'], input[name='campaign[from]'], [name='campaign[link_tracking]']", count: 0
    assert_select "#edit-content", count: 0
  end

  test "a campaign's From and tracking are saved from its editor's root" do
    campaign = Nuntius::Campaign.create!(name: "Spring", transport: "mail", list: nuntius_lists(:valentines), layout: @layout)
    design = submitted_design(@layout, text: "Spring is here", data: {"from" => "news@example.com", "linkTracking" => true, "openTracking" => true})

    patch "/nuntius/admin/campaigns/#{campaign.id}", params: {campaign: {transport: "sms", design_json: design[:document], design_mjml: design[:mjml]}}

    campaign.reload
    assert_equal ["news@example.com", true, true, "mail"], [campaign.from, campaign.link_tracking, campaign.open_tracking, campaign.transport]
  end

  test "a new campaign starts from what it sends, and for an email its layout" do
    Nuntius::Layout.create!(name: "Other", json: layout_json, mjml: layout_mjml)

    get "/nuntius/admin/campaigns/new"
    assert_select "a[href='/nuntius/admin/campaigns/new?transport=mail']"
    assert_select "a[href='/nuntius/admin/campaigns/new?transport=push']", count: 0

    get "/nuntius/admin/campaigns/new", params: {transport: "mail"}
    assert_select "a[href='/nuntius/admin/campaigns/new?layout_id=#{@layout.id}&transport=mail']"

    get "/nuntius/admin/campaigns/new", params: {transport: "mail", layout_id: @layout.id}
    assert_select "[data-controller='tess-edit']"
    assert_select "input[type=hidden][name='campaign[transport]'][value=mail]"
    assert_select "a[href='/nuntius/admin/campaigns/new?transport=mail']", text: "Back"
  end

  test "converting a template with an old layout from its page" do
    template = Nuntius::Template.create!(template_attributes(layout_id: nil, old_layout: nuntius_old_layouts(:one), subject: "Hi", html: "<p>Hello</p>"))

    get "/nuntius/admin/templates/#{template.id}/edit"
    assert_select "button[formaction='/nuntius/admin/templates/#{template.id}/convert']"

    patch "/nuntius/admin/templates/#{template.id}/convert", params: {template: {layout_id: @layout.id}}

    assert_redirected_to "/nuntius/admin/templates/#{template.id}/edit"
    assert template.reload.email_design?
    assert_includes template.html, "Hello"
  end

  test "converting without a layout shows why" do
    template = Nuntius::Template.create!(template_attributes(layout_id: nil, old_layout: nuntius_old_layouts(:one), subject: "Hi", html: "<p>Hello</p>"))

    patch "/nuntius/admin/templates/#{template.id}/convert", params: {template: {layout_id: ""}}

    assert_response :unprocessable_entity
    assert_includes response.body, "Choose a layout"
    assert_not template.reload.email_design?
  end
end
