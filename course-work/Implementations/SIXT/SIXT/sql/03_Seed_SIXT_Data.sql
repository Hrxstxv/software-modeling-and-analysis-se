USE SIXT;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRY
BEGIN TRAN;
IF EXISTS (SELECT 1 FROM dbo.Roles) OR EXISTS (SELECT 1 FROM dbo.Countries) OR EXISTS (SELECT 1 FROM dbo.CarCategories) OR EXISTS (SELECT 1 FROM dbo.Services)
 THROW 50100, 'Seed requires an empty SIXT database. No existing data will be overwritten.', 1;
INSERT dbo.Roles(Name) VALUES ('Customer'),('Employee'),('Administrator'),('Business Analyst');
INSERT dbo.Countries(Name,ISOCode) VALUES ('Bulgaria','BG'),('Germany','DE'),('Austria','AT');
INSERT dbo.Cities(CountryID,Name) SELECT c.CountryID,x.City FROM (VALUES ('BG','Sofia'),('BG','Plovdiv'),('DE','Berlin'),('DE','Munich'),('AT','Vienna'),('AT','Salzburg')) x(Code,City) JOIN dbo.Countries c ON c.ISOCode=x.Code;
INSERT dbo.Branches(CityID,Name,Address) SELECT CityID,Name+' Airport','Demo airport office' FROM dbo.Cities;
INSERT dbo.CarCategories(Code,Name,DailyRate) VALUES ('ECO','Economy',30),('COM','Compact',45),('SUV','SUV',75),('PRE','Premium',110),('LUX','Luxury',160);
INSERT dbo.Services(Name,Price,Description) VALUES ('GPS',12,'Per rental'),('Child seat',18,'Per rental'),('Additional driver',25,'Per rental'),('Wi-Fi',15,'Per rental');
DECLARE @i int=1;
WHILE @i<=120
BEGIN
 INSERT dbo.Users(RoleID,Username,PasswordHash) SELECT RoleID,CONCAT('customer',@i),'DEMO_ONLY_NOT_A_PASSWORD_HASH' FROM dbo.Roles WHERE Name='Customer';
 INSERT dbo.Customers(UserID,FirstName,LastName,Email,Phone,BirthDate) VALUES (CONVERT(int,SCOPE_IDENTITY()),CONCAT('Demo',@i),'Customer',CONCAT('customer',@i,'@example.invalid'),CONCAT('DEMO-',@i),DATEADD(day,-@i*31,CONVERT(date,'1995-01-01')));
 SET @i+=1;
END;
INSERT dbo.Users(RoleID,Username,PasswordHash) SELECT r.RoleID,CONCAT('employee',b.BranchID),'DEMO_ONLY_NOT_A_PASSWORD_HASH' FROM dbo.Branches b CROSS JOIN dbo.Roles r WHERE r.Name='Employee';
INSERT dbo.Employees(UserID,BranchID,FirstName,LastName,HireDate) SELECT u.UserID,b.BranchID,'Demo','Employee','2024-01-01' FROM dbo.Branches b JOIN dbo.Users u ON u.Username=CONCAT('employee',b.BranchID);
INSERT dbo.Users(RoleID,Username,PasswordHash) SELECT RoleID,CASE WHEN Name='Administrator' THEN 'demo_admin' ELSE 'demo_analyst' END,'DEMO_ONLY_NOT_A_PASSWORD_HASH' FROM dbo.Roles WHERE Name IN ('Administrator','Business Analyst');
INSERT dbo.Vehicles(CategoryID,BranchID,RegistrationCountryID,VIN,RegistrationNumber,Brand,Model,Status)
SELECT k.CategoryID,b.BranchID,c.CountryID,CONCAT('DEMO',RIGHT(REPLICATE('0',13)+CONVERT(varchar(13),ROW_NUMBER() OVER(ORDER BY b.BranchID,k.CategoryID,n.n)),13)),CONCAT('DEMO-',b.BranchID,'-',k.CategoryID,'-',n.n),CASE k.Code WHEN 'ECO' THEN 'Toyota' WHEN 'COM' THEN 'Volkswagen' WHEN 'SUV' THEN 'Hyundai' WHEN 'PRE' THEN 'BMW' ELSE 'Mercedes-Benz' END,CASE k.Code WHEN 'ECO' THEN 'Yaris' WHEN 'COM' THEN 'Golf' WHEN 'SUV' THEN 'Tucson' WHEN 'PRE' THEN '3 Series' ELSE 'E-Class' END,'Available'
FROM dbo.Branches b JOIN dbo.Cities c ON c.CityID=b.CityID CROSS JOIN dbo.CarCategories k CROSS JOIN (VALUES(1),(2)) n(n);
-- One reservation per vehicle per month; non-overlapping historical periods.
;WITH V AS (SELECT *,ROW_NUMBER() OVER(ORDER BY VehicleID) rn FROM dbo.Vehicles), C AS (SELECT CustomerID,ROW_NUMBER() OVER(ORDER BY CustomerID) rn FROM dbo.Customers), M AS (SELECT n FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) m(n))
INSERT dbo.Reservations(CustomerID,CategoryID,PickupBranchID,ReturnBranchID,ReservationNumber,CreatedAt,StartDateTime,EndDateTime,Status,AgreedDailyRate)
SELECT c.CustomerID,v.CategoryID,v.BranchID,v.BranchID,CONCAT('DEMO-R-',v.VehicleID,'-',m.n),DATEADD(day,-10,d.StartAt),d.StartAt,DATEADD(day,2+(v.rn+m.n)%7,d.StartAt),CASE WHEN (v.rn+m.n)%10=0 THEN 'Cancelled' WHEN (v.rn+m.n)%10=1 THEN 'NoShow' ELSE 'Fulfilled' END,k.DailyRate
FROM V v CROSS JOIN M m JOIN C c ON c.rn=1+(v.rn*7+m.n*13)%120 JOIN dbo.CarCategories k ON k.CategoryID=v.CategoryID CROSS APPLY (SELECT DATEADD(day,1+v.rn%10,DATEADD(month,m.n,CONVERT(datetime2(0),'2025-01-01T10:00:00'))) StartAt) d;
INSERT dbo.Rentals(ReservationID,VehicleID,EmployeeID,ContractNumber,PickupDateTime,ReturnDateTime,Status,TotalPrice,AgreedDailyRate)
SELECT s.ReservationID,v.VehicleID,e.EmployeeID,CONCAT('DEMO-C-',s.ReservationID),s.StartDateTime,s.EndDateTime,'Completed',DATEDIFF(day,s.StartDateTime,s.EndDateTime)*s.AgreedDailyRate,s.AgreedDailyRate
FROM dbo.Reservations s JOIN dbo.Vehicles v ON s.ReservationNumber LIKE CONCAT('DEMO-R-',v.VehicleID,'-%') JOIN dbo.Employees e ON e.BranchID=s.PickupBranchID WHERE s.Status='Fulfilled';
;WITH S AS (SELECT *,ROW_NUMBER() OVER(ORDER BY ServiceID) rn FROM dbo.Services)
INSERT dbo.RentalServices(RentalID,ServiceID,Quantity,UnitPrice) SELECT r.RentalID,s.ServiceID,1,s.Price FROM dbo.Rentals r CROSS JOIN S s WHERE (r.RentalID+s.rn)%4=0 OR (r.RentalID+s.rn)%7=0;
UPDATE dbo.Rentals SET TotalPrice=dbo.ufn_CalculateRentalPrice(RentalID);
INSERT dbo.Payments(RentalID,Amount,PaymentDate,Method,Status)
SELECT RentalID,TotalPrice,ReturnDateTime,CASE RentalID%3 WHEN 0 THEN 'Credit card' WHEN 1 THEN 'Debit card' ELSE 'Bank transfer' END,'Completed' FROM dbo.Rentals;
INSERT dbo.Payments(RentalID,Amount,PaymentDate,Method,Status) SELECT RentalID,TotalPrice,DATEADD(minute,-15,ReturnDateTime),'Credit card','Failed' FROM dbo.Rentals WHERE RentalID%9=0;
COMMIT;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK;
 THROW;
END CATCH;
GO
SELECT t.name AS TableName,SUM(p.rows) AS RowCount FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id IN (0,1) GROUP BY t.name ORDER BY t.name;
SELECT Status,COUNT(*) AS Reservations FROM dbo.Reservations GROUP BY Status;
SELECT MONTH(PaymentDate) AS PaymentMonth,SUM(Amount) AS RevenueEUR FROM dbo.Payments WHERE Status='Completed' GROUP BY MONTH(PaymentDate) ORDER BY PaymentMonth;
GO
