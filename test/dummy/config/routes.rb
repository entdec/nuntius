# frozen_string_literal: true

Rails.application.routes.draw do
  mount Nuntius::Engine => "/nuntius"
  mount Mensa::Engine => "/mensa"
  mount Liquidum::Engine => "/liquidum"
  mount Arcie::Rails::Engine => "/arcie"

  root to: redirect("/nuntius")
end
