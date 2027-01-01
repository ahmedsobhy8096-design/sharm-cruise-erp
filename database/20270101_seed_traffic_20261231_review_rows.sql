-- One-time, idempotent staging of the 22 booking rows from both workbook variants.
-- This intentionally does not create live bookings.
insert into public.traffic_import_rows
(batch_id,source_sheet,source_row,row_kind,payload,reconciliation_status,review_note)
select b.id,v.source_sheet,v.source_row,'booking',v.payload::jsonb,
       case when (v.source_sheet='DINNER .' and v.source_row=27)
              or (v.source_sheet='Sheet2' and v.source_row=12) then 'conflict'
            else 'pending' end,
       case when v.source_sheet='DINNER .' and v.source_row=27
            then 'Conflicts with Sheet2 row 12: hotel is DIVE INN versus HADABA.'
            when v.source_sheet='Sheet2' and v.source_row=12
            then 'Conflicts with DINNER . row 27: hotel is HADABA versus DIVE INN.'
            else null end
from public.traffic_import_batches b
cross join (values
('DINNER .',5,'{"company":"FANTASTIC","nationality":"RUS","hotel":"Parrotel aqua park.","room":"7654","adults":3,"children":1,"infants":0,"pickup_time":"05:00","notes":"0 10 28872051","guide":"المندوب","driver":"LIBERTY"}'),
('DINNER .',6,'{"company":"ALAA EL DEN","hotel":"PORTO","adults":1,"children":1,"infants":0,"pickup_time":"05:10","notes":"+7 977 479-22-53","driver":"KHALED"}'),
('DINNER .',10,'{"company":"FANTASTIC","hotel":"SHARM PLAZA","room":"8058 &7227","adults":4,"children":0,"infants":0,"pickup_time":"04:45","notes":"0 10 28872051","guide":"المندوب","driver":"SAMEH"}'),
('DINNER .',11,'{"company":"FANTASTIC","nationality":"EGY","hotel":"حى النور","adults":2,"children":0,"infants":0,"pickup_time":"05:05","notes":"G.01027242426","driver":"MOHAMED"}'),
('DINNER .',12,'{"company":"Tural travel","hotel":"DELTA SHARM RESORT","adults":2,"children":0,"infants":0,"pickup_time":"05:15","driver":"+20 10 19405389"}'),
('DINNER .',16,'{"company":"TIMPL","hotel":"ALBATROS AQUA PARK","room":"8158","adults":4,"children":0,"infants":2,"pickup_time":"04:50","notes":"G.+972504345099","driver":"SAMEH"}'),
('DINNER .',17,'{"company":"FANTASTIC","hotel":"GRAND HOTEL","room":"928","adults":2,"children":0,"infants":0,"pickup_time":"05:00","notes":"0 10 28872051","guide":"المندوب"}'),
('DINNER .',22,'{"company":"TIMPL","hotel":"CATARACT RESORT","room":"710","adults":2,"children":0,"infants":0,"pickup_time":"05:00","notes":"G.+79535816814","driver":"SAMEH"}'),
('DINNER .',23,'{"company":"HIMA SAFARI","hotel":"HARD ROOCK NAAMA","adults":6,"children":0,"infants":0,"pickup_time":"05:05","notes":"+20 11 51225352","driver":"YOUSEF"}'),
('DINNER .',24,'{"company":"BASEM","hotel":"NAAMA VIEW","adults":2,"children":0,"infants":0,"driver":"ذهاب وعوده"}'),
('DINNER .',27,'{"company":"ROYAL SHARM","nationality":"ITA","hotel":"DIVE INN","adults":2,"children":0,"infants":0,"pickup_time":"05:10","driver":"liberty"}'),
('Sheet2',5,'{"company":"FANTASTIC","nationality":"RUS","hotel":"Parrotel aqua park.","room":"7654","adults":3,"children":1,"infants":0,"pickup_time":"05:00","notes":"0 10 28872051","guide":"المندوب","driver":"LIBERTY"}'),
('Sheet2',6,'{"company":"ALAA EL DEN","hotel":"PORTO","adults":1,"children":1,"infants":0,"pickup_time":"05:10","notes":"+7 977 479-22-53","driver":"KHALED"}'),
('Sheet2',10,'{"company":"TIMPL","hotel":"ALBATROS AQUA PARK","room":"8158","adults":4,"children":0,"infants":2,"pickup_time":"04:50","notes":"G.+972504345099","driver":"SAMEH"}'),
('Sheet2',11,'{"company":"FANTASTIC","hotel":"GRAND HOTEL","room":"928","adults":2,"children":0,"infants":0,"pickup_time":"05:00","notes":"0 10 28872051","guide":"المندوب"}'),
('Sheet2',12,'{"company":"ROYAL SHARM","nationality":"ITA","hotel":"HADABA","adults":2,"children":0,"infants":0,"pickup_time":"05:10","driver":"G.O1018458820"}'),
('Sheet2',13,'{"company":"Tural travel","hotel":"DELTA SHARM RESORT","adults":2,"children":0,"infants":0,"pickup_time":"05:15"}'),
('Sheet2',14,'{"company":"FANTASTIC","nationality":"EGY","hotel":"حى النور","adults":2,"children":0,"infants":0,"pickup_time":"05:05","notes":"G.01027242426"}'),
('Sheet2',17,'{"company":"TIMPL","hotel":"CATARACT RESORT","room":"710","adults":2,"children":0,"infants":0,"pickup_time":"05:00","notes":"G.+79535816814","driver":"SAMEH"}'),
('Sheet2',18,'{"company":"HIMA SAFARI","hotel":"HARD ROOCK NAAMA","adults":6,"children":0,"infants":0,"pickup_time":"05:05","notes":"+20 11 51225352","driver":"YOUSEF"}'),
('Sheet2',19,'{"company":"BASEM","hotel":"NAAMA VIEW","adults":2,"children":0,"infants":0,"driver":"G.01011524671"}'),
('Sheet2',20,'{"company":"FANTASTIC","hotel":"SHARM PLAZA","room":"8058 &7227","adults":4,"children":0,"infants":0,"pickup_time":"04:45","notes":"0 10 28872051"}')
) as v(source_sheet,source_row,payload)
where b.source_file='SHARM CRUISE  traffic 31-12-2026.xlsx'
  and b.trip_date=date '2026-12-31'
  and not exists (
    select 1 from public.traffic_import_rows r
    where r.batch_id=b.id and r.source_sheet=v.source_sheet and r.source_row=v.source_row
  );
