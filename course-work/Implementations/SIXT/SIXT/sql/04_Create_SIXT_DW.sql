USE master;
GO
IF DB_ID('SIXT_DW') IS NULL CREATE DATABASE SIXT_DW;
GO
USE SIXT_DW;
GO
SET XACT_ABORT ON;
BEGIN TRY
BEGIN TRAN;
IF NOT EXISTS (SELECT 1 FROM SIXT.dbo.Reservations) THROW 50101, 'SIXT has no reservations.', 1;
CREATE TABLE dbo.DimDate (DateKey int PRIMARY KEY, FullDate date NOT NULL UNIQUE, CalendarYear int NOT NULL, CalendarQuarter int NOT NULL, CalendarMonth int NOT NULL, DayOfMonth int NOT NULL);
CREATE TABLE dbo.DimCustomer (CustomerKey int PRIMARY KEY, FirstName nvarchar(100) NOT NULL, LastName nvarchar(100) NOT NULL, BirthDate date NOT NULL);
CREATE TABLE dbo.DimBranch (BranchKey int PRIMARY KEY, BranchName nvarchar(100) NOT NULL, City nvarchar(100) NOT NULL, Country nvarchar(100) NOT NULL);
CREATE TABLE dbo.DimVehicle (VehicleKey int PRIMARY KEY, Brand nvarchar(80) NOT NULL, Model nvarchar(80) NOT NULL, VIN varchar(17) NOT NULL);
CREATE TABLE dbo.DimCategory (CategoryKey int PRIMARY KEY, Code nvarchar(20) NOT NULL, CategoryName nvarchar(100) NOT NULL);
CREATE TABLE dbo.DimPaymentMethod (MethodKey int IDENTITY PRIMARY KEY, Method nvarchar(30) NOT NULL UNIQUE);
CREATE TABLE dbo.DimReservationStatus (StatusKey int IDENTITY PRIMARY KEY, Status varchar(20) NOT NULL UNIQUE);
CREATE TABLE dbo.FactReservations (ReservationID int PRIMARY KEY, CustomerKey int NOT NULL REFERENCES dbo.DimCustomer(CustomerKey), CategoryKey int NOT NULL REFERENCES dbo.DimCategory(CategoryKey), PickupBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), ReturnBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), CreatedDateKey int NOT NULL REFERENCES dbo.DimDate(DateKey), StartDateKey int NOT NULL REFERENCES dbo.DimDate(DateKey), EndDateKey int NOT NULL REFERENCES dbo.DimDate(DateKey), StatusKey int NOT NULL REFERENCES dbo.DimReservationStatus(StatusKey), ReservationCount int NOT NULL, CancelledCount int NOT NULL, AgreedDailyRate decimal(12,2) NOT NULL);
CREATE TABLE dbo.FactRentals (RentalID int PRIMARY KEY, CustomerKey int NOT NULL REFERENCES dbo.DimCustomer(CustomerKey), CategoryKey int NOT NULL REFERENCES dbo.DimCategory(CategoryKey), PickupBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), ReturnBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), VehicleKey int NOT NULL REFERENCES dbo.DimVehicle(VehicleKey), PickupDateKey int NULL REFERENCES dbo.DimDate(DateKey), ReturnDateKey int NULL REFERENCES dbo.DimDate(DateKey), RentalStatus varchar(20) NOT NULL, CompletedCount int NOT NULL, RentalDays int NULL, TotalPrice decimal(12,2) NULL, ExtrasAmount decimal(18,2) NOT NULL);
CREATE TABLE dbo.FactPayments (PaymentID int PRIMARY KEY, CustomerKey int NOT NULL REFERENCES dbo.DimCustomer(CustomerKey), CategoryKey int NOT NULL REFERENCES dbo.DimCategory(CategoryKey), PickupBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), ReturnBranchKey int NOT NULL REFERENCES dbo.DimBranch(BranchKey), VehicleKey int NOT NULL REFERENCES dbo.DimVehicle(VehicleKey), PaymentDateKey int NOT NULL REFERENCES dbo.DimDate(DateKey), MethodKey int NOT NULL REFERENCES dbo.DimPaymentMethod(MethodKey), PaymentStatus varchar(20) NOT NULL, Amount decimal(12,2) NOT NULL, SuccessfulAmount decimal(12,2) NOT NULL);
DECLARE @d date, @last date;
SELECT @d=MIN(d), @last=MAX(d) FROM (
SELECT CAST(CreatedAt AS date) d FROM SIXT.dbo.Reservations UNION ALL
SELECT CAST(StartDateTime AS date) FROM SIXT.dbo.Reservations UNION ALL
SELECT CAST(EndDateTime AS date) FROM SIXT.dbo.Reservations UNION ALL
SELECT CAST(PickupDateTime AS date) FROM SIXT.dbo.Rentals UNION ALL
SELECT CAST(ReturnDateTime AS date) FROM SIXT.dbo.Rentals UNION ALL
SELECT CAST(PaymentDate AS date) FROM SIXT.dbo.Payments) x;
WHILE @d <= @last
BEGIN
 INSERT dbo.DimDate VALUES(CONVERT(int,CONVERT(char(8),@d,112)),@d,YEAR(@d),DATEPART(quarter,@d),MONTH(@d),DAY(@d));
 SET @d=DATEADD(day,1,@d);
END;
INSERT dbo.DimCustomer SELECT CustomerID, FirstName, LastName, BirthDate FROM SIXT.dbo.Customers;
INSERT dbo.DimBranch SELECT b.BranchID,b.Name,c.Name,k.Name FROM SIXT.dbo.Branches b JOIN SIXT.dbo.Cities c ON c.CityID=b.CityID JOIN SIXT.dbo.Countries k ON k.CountryID=c.CountryID;
INSERT dbo.DimVehicle SELECT VehicleID,Brand,Model,VIN FROM SIXT.dbo.Vehicles;
INSERT dbo.DimCategory SELECT CategoryID,Code,Name FROM SIXT.dbo.CarCategories;
INSERT dbo.DimPaymentMethod (Method) SELECT DISTINCT Method FROM SIXT.dbo.Payments;
INSERT dbo.DimReservationStatus (Status) SELECT DISTINCT Status FROM SIXT.dbo.Reservations;
INSERT dbo.FactReservations SELECT r.ReservationID,r.CustomerID,r.CategoryID,r.PickupBranchID,r.ReturnBranchID,CONVERT(int,CONVERT(char(8),r.CreatedAt,112)),CONVERT(int,CONVERT(char(8),r.StartDateTime,112)),CONVERT(int,CONVERT(char(8),r.EndDateTime,112)),s.StatusKey,1,CASE WHEN r.Status='Cancelled' THEN 1 ELSE 0 END,r.AgreedDailyRate FROM SIXT.dbo.Reservations r JOIN dbo.DimReservationStatus s ON s.Status=r.Status;
INSERT dbo.FactRentals SELECT l.RentalID,r.CustomerID,r.CategoryID,r.PickupBranchID,r.ReturnBranchID,l.VehicleID,CONVERT(int,CONVERT(char(8),l.PickupDateTime,112)),CONVERT(int,CONVERT(char(8),l.ReturnDateTime,112)),l.Status,CASE WHEN l.Status='Completed' THEN 1 ELSE 0 END,CASE WHEN l.ReturnDateTime IS NOT NULL THEN CONVERT(int,CEILING(DATEDIFF_BIG(second,l.PickupDateTime,l.ReturnDateTime)/86400.0)) END,l.TotalPrice,COALESCE((SELECT SUM(s.Quantity*s.UnitPrice) FROM SIXT.dbo.RentalServices s WHERE s.RentalID=l.RentalID),0) FROM SIXT.dbo.Rentals l JOIN SIXT.dbo.Reservations r ON r.ReservationID=l.ReservationID;
INSERT dbo.FactPayments SELECT p.PaymentID,r.CustomerID,r.CategoryID,r.PickupBranchID,r.ReturnBranchID,l.VehicleID,CONVERT(int,CONVERT(char(8),p.PaymentDate,112)),m.MethodKey,p.Status,p.Amount,CASE WHEN p.Status='Completed' THEN p.Amount ELSE 0 END FROM SIXT.dbo.Payments p JOIN SIXT.dbo.Rentals l ON l.RentalID=p.RentalID JOIN SIXT.dbo.Reservations r ON r.ReservationID=l.ReservationID JOIN dbo.DimPaymentMethod m ON m.Method=p.Method;
COMMIT;
END TRY
BEGIN CATCH
IF @@TRANCOUNT>0 ROLLBACK;
THROW;
END CATCH;
GO
SELECT t.name AS TableName,SUM(p.rows) AS RecordCount FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id IN (0,1) GROUP BY t.name ORDER BY t.name;
SELECT d.CalendarYear,d.CalendarMonth,SUM(f.SuccessfulAmount) AS CashReceiptsEUR FROM dbo.FactPayments f JOIN dbo.DimDate d ON d.DateKey=f.PaymentDateKey GROUP BY d.CalendarYear,d.CalendarMonth ORDER BY 1,2;
