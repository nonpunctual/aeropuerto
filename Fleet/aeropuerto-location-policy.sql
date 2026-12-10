SELECT 1
WHERE NOT EXISTS (
  SELECT 1
  FROM file
  WHERE path = '/Applications/Utilities/aeropuerto.app')
OR EXISTS (
  SELECT 1
  FROM plist
  WHERE path = '/private/var/db/locationd/clients.plist'
  AND key LIKE '%:icom.nonpunctual.aeropuerto:'
  AND subkey = 'Authorized'
  AND value = '1');
