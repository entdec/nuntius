# frozen_string_literal: true

# An email address is on a list once (Subscriber, by lower case). The ones on a list more than once become one: the
# first made is kept, unsubscribed if any of them was (someone who unsubscribed stays so), a test recipient if any
# was, its empty fields filled from the others; their messages move to it, the others go, the lists' counts are
# counted again.
class UniqueNuntiusSubscriberEmails < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL
      CREATE TEMPORARY TABLE nuntius_subscriber_duplicates ON COMMIT DROP AS
      SELECT id, FIRST_VALUE(id) OVER (PARTITION BY list_id, LOWER(TRIM(email)) ORDER BY created_at, id) AS kept_id
      FROM nuntius_subscribers
      WHERE email IS NOT NULL AND TRIM(email) <> '';

      DELETE FROM nuntius_subscriber_duplicates WHERE id = kept_id;

      UPDATE nuntius_subscribers kept SET
        unsubscribed_at = COALESCE(kept.unsubscribed_at, merged.unsubscribed_at),
        test_recipient = kept.test_recipient OR merged.test_recipient,
        first_name = COALESCE(NULLIF(kept.first_name, ''), merged.first_name),
        last_name = COALESCE(NULLIF(kept.last_name, ''), merged.last_name),
        phone_number = COALESCE(NULLIF(kept.phone_number, ''), merged.phone_number),
        tags = COALESCE(NULLIF(kept.tags, ''), merged.tags),
        nuntiable_type = COALESCE(kept.nuntiable_type, merged.nuntiable_type),
        nuntiable_id = COALESCE(kept.nuntiable_id, merged.nuntiable_id)
      FROM (
        SELECT d.kept_id, MIN(s.unsubscribed_at) AS unsubscribed_at, BOOL_OR(s.test_recipient) AS test_recipient,
          MAX(NULLIF(s.first_name, '')) AS first_name, MAX(NULLIF(s.last_name, '')) AS last_name,
          MAX(NULLIF(s.phone_number, '')) AS phone_number, MAX(NULLIF(s.tags, '')) AS tags,
          MAX(s.nuntiable_type) AS nuntiable_type, (ARRAY_AGG(s.nuntiable_id) FILTER (WHERE s.nuntiable_id IS NOT NULL))[1] AS nuntiable_id
        FROM nuntius_subscriber_duplicates d JOIN nuntius_subscribers s ON s.id = d.id
        GROUP BY d.kept_id
      ) merged
      WHERE kept.id = merged.kept_id;

      UPDATE nuntius_messages m SET subscriber_id = d.kept_id
      FROM nuntius_subscriber_duplicates d WHERE m.subscriber_id = d.id;

      DELETE FROM nuntius_subscribers s USING nuntius_subscriber_duplicates d WHERE s.id = d.id;

      UPDATE nuntius_lists l SET subscribers_count = (SELECT COUNT(*) FROM nuntius_subscribers s WHERE s.list_id = l.id);
    SQL

    add_index :nuntius_subscribers, "list_id, LOWER(email)", unique: true, where: "email IS NOT NULL AND email <> ''",
      name: "index_nuntius_subscribers_on_list_id_and_email"
  end

  def down
    remove_index :nuntius_subscribers, name: "index_nuntius_subscribers_on_list_id_and_email"
  end
end
