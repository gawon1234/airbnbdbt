{{ config(materialized='incremental' , unique_key='LISTING_ID') }}


SELECT * FROM  {{ ref('bronze_listings') }}

{% if is_incremental() %}
    WHERE CREATED_AT > (SELECT COALESCE(MAX(CREATED_AT), '1900-01-01') FROM {{ this }})
{% endif %}