
  {{
    config(
      severity = 'warn'
      )
  }}


select 
1
FROM {{ source("raw", 'raw_bookings') }}
WHERE booking_amount < 200