{{ config(materialized='incremental') }}

 select * from {{ source('raw', 'raw_bookings') }}

 {% if is_incremental()  %}
WHERE created_at > ( select coalesce( MAX( created_at ) , '1900-01-01') from {{this}} )

 {% endif %}