USE SIXT;
GO
CREATE OR ALTER PROCEDURE dbo.usp_CreateReservation
 @CustomerID int, @CategoryID int, @PickupBranchID int, @ReturnBranchID int,
 @StartDateTime datetime2(0), @EndDateTime datetime2(0)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @StartDateTime IS NULL OR @EndDateTime IS NULL OR @EndDateTime <= @StartDateTime
  THROW 50001, 'Invalid reservation dates.', 1;
 IF NOT EXISTS (SELECT 1 FROM dbo.Customers c JOIN dbo.Users u ON u.UserID=c.UserID WHERE c.CustomerID=@CustomerID AND u.IsActive=1)
  THROW 50002, 'Active customer not found.', 1;
 DECLARE @Rate decimal(12,2);
 SELECT @Rate=DailyRate FROM dbo.CarCategories WHERE CategoryID=@CategoryID;
 IF @Rate IS NULL THROW 50003, 'Category not found.', 1;
 IF NOT EXISTS (SELECT 1 FROM dbo.Branches WHERE BranchID=@PickupBranchID) OR NOT EXISTS (SELECT 1 FROM dbo.Branches WHERE BranchID=@ReturnBranchID)
  THROW 50004, 'Branch not found.', 1;
 DECLARE @Number nvarchar(40)=CONCAT('RES-',CONVERT(varchar(36),NEWID()));
 INSERT dbo.Reservations(CustomerID,CategoryID,PickupBranchID,ReturnBranchID,ReservationNumber,StartDateTime,EndDateTime,Status,AgreedDailyRate)
 VALUES(@CustomerID,@CategoryID,@PickupBranchID,@ReturnBranchID,@Number,@StartDateTime,@EndDateTime,'Pending',@Rate);
 SELECT CONVERT(int,SCOPE_IDENTITY()) AS ReservationID,@Number AS ReservationNumber;
END;
GO
CREATE OR ALTER FUNCTION dbo.ufn_CalculateRentalPrice(@RentalID int)
RETURNS decimal(18,2)
AS
BEGIN
 DECLARE @Price decimal(18,2), @Extras decimal(18,2);
 SELECT @Price=CEILING(DATEDIFF_BIG(SECOND,COALESCE(r.PickupDateTime,s.StartDateTime),COALESCE(r.ReturnDateTime,s.EndDateTime))/86400.0)*r.AgreedDailyRate
 FROM dbo.Rentals r JOIN dbo.Reservations s ON s.ReservationID=r.ReservationID
 WHERE r.RentalID=@RentalID AND r.Status<>'Cancelled'
 AND COALESCE(r.ReturnDateTime,s.EndDateTime)>COALESCE(r.PickupDateTime,s.StartDateTime);
 SELECT @Extras=COALESCE(SUM(CONVERT(decimal(18,2),Quantity)*UnitPrice),0) FROM dbo.RentalServices WHERE RentalID=@RentalID;
 RETURN @Price+@Extras;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_PreventOverlappingRentals
ON dbo.Rentals AFTER INSERT, UPDATE
AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Reservations s ON s.ReservationID=i.ReservationID JOIN dbo.Vehicles v ON v.VehicleID=i.VehicleID
 WHERE i.Status IN ('Scheduled','Active') AND (s.Status='Cancelled' OR v.Status IN ('Maintenance','Inactive') OR v.CategoryID<>s.CategoryID))
  THROW 50005, 'Invalid vehicle or reservation for rental.', 1;
 IF EXISTS (
 SELECT 1 FROM inserted i JOIN dbo.Reservations a ON a.ReservationID=i.ReservationID
 JOIN dbo.Rentals r WITH (UPDLOCK,HOLDLOCK) ON r.VehicleID=i.VehicleID AND r.RentalID<>i.RentalID
 JOIN dbo.Reservations b ON b.ReservationID=r.ReservationID
 WHERE i.Status<>'Cancelled' AND r.Status<>'Cancelled'
 AND COALESCE(i.PickupDateTime,a.StartDateTime)<CASE WHEN r.Status='Active' AND b.EndDateTime<SYSDATETIME() THEN CONVERT(datetime2(0),'9999-12-31') ELSE COALESCE(r.ReturnDateTime,b.EndDateTime) END
 AND COALESCE(r.PickupDateTime,b.StartDateTime)<CASE WHEN i.Status='Active' AND a.EndDateTime<SYSDATETIME() THEN CONVERT(datetime2(0),'9999-12-31') ELSE COALESCE(i.ReturnDateTime,a.EndDateTime) END
 ) THROW 50006, 'Overlapping rental periods for the same vehicle.', 1;
END;
GO
SELECT name,type_desc FROM sys.objects WHERE name IN ('usp_CreateReservation','ufn_CalculateRentalPrice','trg_PreventOverlappingRentals');
GO
