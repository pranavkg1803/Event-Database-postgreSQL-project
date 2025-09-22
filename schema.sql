/*Put your CREATE TABLE statements (and any other schema related definitions like functions, triggers) here*/
DROP TABLE IF EXISTS gig CASCADE;
DROP TABLE IF EXISTS act CASCADE;
DROP TABLE IF EXISTS act_gig CASCADE;
DROP TABLE IF EXISTS ticket CASCADE;
DROP TABLE IF EXISTS gig_ticket CASCADE;

DROP TABLE IF EXISTS venue CASCADE;
CREATE TABLE act(
    actID SERIAL NOT NULL PRIMARY KEY,
    actname VARCHAR(100),
    genre VARCHAR(100),
    standardfee INTEGER
);

CREATE TABLE gig(
    gigID SERIAL NOT NULL PRIMARY KEY,
    venueID INTEGER,
    gigtitle VARCHAR(100),
    gigdatetime TIMESTAMP CHECK (EXTRACT(HOUR FROM gigdatetime) >= 9),
    gigstatus VARCHAR(10) DEFAULT 'GoingAhead'
);
CREATE TABLE act_gig(
    actID INTEGER,
    gigID INTEGER,
    actgigfee INTEGER CHECK (actgigfee >= 0),
    ontime TIMESTAMP,
    duration INTEGER CHECK (duration >= 0 AND duration <= 90), --Also need to make sure if we have 2 acts back to back that an act can not have performed total 90 mins without a break
    FOREIGN KEY(actID) REFERENCES act(actID) ON DELETE SET NULL ON UPDATE CASCADE,
    FOREIGN KEY(gigID) REFERENCES gig(gigID) ON DELETE SET NULL ON UPDATE CASCADE
);
CREATE TABLE ticket( -- this is the actual ticket that a customer will have.
    ticketID SERIAL,
    gigID INTEGER,
    pricetype VARCHAR(2),
    cost INTEGER,
    customername VARCHAR(100),
    customeremail VARCHAR(100) NOT NULL,
    FOREIGN KEY(gigID) REFERENCES gig(gigID) ON DELETE SET NULL ON UPDATE CASCADE
);
CREATE TABLE gig_ticket( --this has the info for the ticket for any given gig
    gigID INTEGER ,
    pricetype VARCHAR(2),
    price INTEGER CHECK (price >=0),
    FOREIGN KEY(gigID) REFERENCES gig(gigID) ON DELETE SET NULL ON UPDATE CASCADE
);
CREATE TABLE venue(
    venueID SERIAL,
    venuename VARCHAR(100),
    hirecost INTEGER,
    capacity INTEGER
);




CREATE OR REPLACE FUNCTION checkEnoughGapBetweenEvents(startA TIMESTAMP, finishA TIMESTAMP, startB TIMESTAMP, finishB TIMESTAMP, gap INTEGER)
    returns BOOLEAN
    AS $$
        BEGIN 
            return Not (
                (finishB + (gap || ' minutes')::INTERVAL > startA AND startB < finishA + (gap || ' minutes')::INTERVAL) --in brackets is if there is overlap
                OR (startA > startB AND finishA > finishB)
                OR (startA < startB AND finishA > finishB)
            );
        END; $$  language plpgsql;

CREATE OR REPLACE FUNCTION isHeadlineAct(theGigID INTEGER, theActID INTEGER, theOntime TIMESTAMP)
    returns BOOLEAN language plpgsql
    AS $$
        BEGIN

            IF NOT EXISTS ( --if no future act then this is the headline act. Unless the future
                SELECT * FROM act_gig WHERE gigID = theGigID AND ontime > theOntime
            ) THEN RETURN TRUE;
            END IF;
            RETURN FALSE;
        END; $$;


CREATE OR REPLACE FUNCTION checkActGig()
    returns TRIGGER
    AS $$
        DECLARE
            previousAct TIMESTAMP;
            afterAct TIMESTAMP;
            previousActID INTEGER;
            AfterActID INTEGER;
        BEGIN 
            RAISE NOTICE 'Checking insertion on Act_gig';
            IF EXISTS(
                SELECT * FROM act_gig where
                act_gig.gigID=New.gigID AND act_gig.actID != New.actId AND( -- same gig, different act
                ((act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) > New.ontime AND act_gig.ontime < (New.ontime + (New.duration || ' minutes')::INTERVAL)) -- other act finishes after we start and starts before we finish
                OR (act_gig.ontime > New.ontime AND (act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) < (New.ontime + (New.duration || ' minutes')::INTERVAL))
                OR (act_gig.ontime < New.ontime AND (act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) > (New.ontime + (New.duration || ' minutes')::INTERVAL)))   
            ) THEN RAISE EXCEPTION 'Overlap detected between acts in same gig';
            END IF;

            IF EXISTS(
                SELECT * FROM act_gig where
                act_gig.gigID=New.gigID AND act_gig.actID = New.actId AND( -- same gig, different act
                ((act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) > New.ontime AND act_gig.ontime < (New.ontime + (New.duration || ' minutes')::INTERVAL)) -- other act finishes after we start and starts before we finish
                OR (act_gig.ontime > New.ontime AND (act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) < (New.ontime + (New.duration || ' minutes')::INTERVAL))
                OR (act_gig.ontime < New.ontime AND (act_gig.ontime + (act_gig.duration || ' minutes')::INTERVAL) > (New.ontime + (New.duration || ' minutes')::INTERVAL)))   
            ) THEN RAISE EXCEPTION 'Overlap detected between acts in same gig';
            END IF;

            -- New act (unless its first act) has more than 20 mins before end of previous gig)
            --select act with latest finish time, that is before New act start time
            SELECT ontime + (duration || ' minutes')::INTERVAL, actID INTO previousAct, previousActID FROM act_gig y 
            WHERE y.gigID=New.gigID AND y.actID != New.actId AND(y.ontime + (y.duration || ' minutes')::INTERVAL < New.ontime) ORDER BY (y.ontime + (y.duration || ' minutes')::INTERVAL) DESC LIMIT 1; 
            IF previousAct IS NOT NULL AND (New.ontime-previousAct > '20 minutes'::INTERVAL)  --we check not null as that means act is first
            THEN RAISE EXCEPTION 'More than 20 mins before the New act';
            END IF;

            IF(previousAct IS NOT NULL AND New.duration = 90 AND previousActID = New.actID 
            AND New.ontime-previousAct < '15 minutes'::INTERVAL) --Act of 90 mins does not have 15 min break
            THEN RAISE EXCEPTION 'Act of 90 mins does not have at least 15 min break, before hand to come on';
            END IF;

            --THis ensures there is less than 20 mins before end of new act and start of next one
            SELECT ontime, actID INTO afterAct, AfterActID FROM act_gig z WHERE z.gigID=New.gigID AND z.actID != New.actId AND 
            (z.ontime > New.ontime + (z.duration || ' minutes')::INTERVAL) ORDER BY ontime ASC LIMIT 1;
            IF afterAct IS NOT NULL AND (afterAct-(New.ontime + (New.duration || ' minutes')::INTERVAL) > '20 minutes'::INTERVAL)  --we check not null as that means act is last ==============
            THEN RAISE EXCEPTION 'More than 20 mins after the New act to the next one';
            END IF;

            IF(afterAct IS NOT NULL AND New.duration = 90 AND afterActID = New.actID 
            AND afterAct-(New.ontime + (New.duration || ' minutes')::INTERVAL) < '15 minutes'::INTERVAL) --Act of 90 mins does not have 15 min break
            THEN RAISE EXCEPTION 'Act of 90 mins does not have at least 15 min break after, to come back on';
            END IF;

            IF EXISTS(
                SELECT * from act_gig x where
                x.actID=New.actID AND x.gigID != New.gigID AND  --same act and different gigID
                EXTRACT(YEAR FROM x.ontime) = EXTRACT(YEAR FROM New.ontime) 
                AND EXTRACT(DOY FROM x.ontime) = EXTRACT(DOY FROM New.ontime) AND ( -- same act, different gig, same day, same year
                ((x.ontime + (x.duration || ' minutes')::INTERVAL) > New.ontime AND x.ontime-('60 minutes'::INTERVAL) < (New.ontime + (New.duration || ' minutes')::INTERVAL)) -- We start before other (gig finishes) and We finish after 180 mins before other gig starts (for a collision)
                OR (x.ontime > New.ontime AND (x.ontime + (x.duration || ' minutes')::INTERVAL) < (New.ontime + (New.duration || ' minutes')::INTERVAL)) --other gig is within our gig
                OR (x.ontime < New.ontime AND (x.ontime + (x.duration || ' minutes')::INTERVAL) > (New.ontime + (New.duration || ' minutes')::INTERVAL)))  --our gig is within another gig
                )THEN RAISE EXCEPTION 'The same act in different gigs must be at least 60 mins apart.';
            END IF;

            RETURN NEW; --this verifies we can insert new rows.
        END; 
    $$ language plpgsql;

CREATE TRIGGER checkActGigTrigger BEFORE INSERT ON act_gig --OR UPDATE
FOR EACH ROW --that is being inserted
EXECUTE PROCEDURE checkActGig();




CREATE OR REPLACE FUNCTION endTimeofGig(theGigID INTEGER) --This returns a TIMESTAMP
    RETURNS TIMESTAMP LANGUAGE plpgsql
    AS $$
        DECLARE 
            endTime TIMESTAMP;
        BEGIN    
            SELECT ontime + (duration || ' minutes')::INTERVAL
            INTO endTime FROM act_gig WHERE gigID = theGigID 
            ORDER BY ontime + (duration || ' minutes')::INTERVAL DESC LIMIT 1; 
            RETURN endTime;
        END; 
    $$;

CREATE OR REPLACE FUNCTION popRockGigs(theGigID INTEGER)
    returns BOOLEAN LANGUAGE plpgsql
    AS $$
        BEGIN
            IF EXISTS (
                SELECT * FROM gig natural join act_gig natural join act WHERE 
                gig.gigID = theGigID AND (act.genre = 'pop' OR act.genre = 'rock'))
                THEN return TRUE;
            END IF;
            return FALSE;
        END;
    $$;



CREATE OR REPLACE FUNCTION checkGigs() --We should check gigs after each time we add a new act too.
    returns TRIGGER language plpgsql
    AS $$
        BEGIN
            IF EXISTS( --endTimeofGig(x.gigID)
                SELECT * from gig x where
                x.venueID=New.venueID AND x.gigID != New.gigID AND 
                EXTRACT(YEAR FROM x.gigdatetime) = EXTRACT(YEAR FROM New.gigdatetime) 
                AND EXTRACT(DOY FROM x.gigdatetime) = EXTRACT(DOY FROM New.gigdatetime) AND ( -- same venue, different gig, same day, same year
                (endTimeofGig(x.gigID) > New.gigdatetime AND x.gigdatetime-('180 minutes'::INTERVAL) < endTimeofGig(New.gigID)) -- We start before other (gig finishes) and We finish after 180 mins before other gig starts (for a collision)
                OR (x.gigdatetime > New.gigdatetime AND endTimeofGig(x.gigID) < endTimeofGig(New.gigID)) --other gig is within our gig
                OR (x.gigdatetime < New.gigdatetime AND endTimeofGig(x.gigID) > endTimeofGig(New.gigID)))  --our gig is within another gig
                )THEN RAISE EXCEPTION 'Overlap detected between gigs at same venue';
            END IF;

            IF (popRockGigs(New.gigID) AND EXTRACT(HOUR FROM endTimeofGig(New.gigID)) >= 23)
                THEN RAISE EXCEPTION 'Pop or Rock gig past 11pm';
            END IF;
            IF (EXTRACT(HOUR FROM endTimeofGig(New.gigID)) >= 01 AND EXTRACT(DOY FROM endTimeofGig(New.gigID)) > EXTRACT(DOY FROM New.gigdatetime))
                THEN RAISE EXCEPTION 'gig past 1am the next day';
            END IF;
            IF (endTimeofGig(New.gigID) < New.gigdatetime + '60 minutes'::INTERVAL)
                THEN RAISE EXCEPTION 'gig does not last 60 mins';
            END IF;
            RETURN NEW;

        END; $$;

CREATE TRIGGER checkGigGap BEFORE INSERT or UPDATE on gig
FOR EACH ROW --that is being inserted
EXECUTE PROCEDURE checkGigs();



CREATE OR REPLACE FUNCTION checkTickets()
    returns TRIGGER language plpgsql
    AS $$
        DECLARE
            theVenueID INTEGER;
            venueCapacity INTEGER;
            ticketsSold INTEGER;
            thepriceType INTEGER; --for checking if the pricetype of the new ticket matches on for the gig
        BEGIN
            RAISE NOTICE 'Doing the check Tickets trigger';
            SELECT venueID INTO theVenueID FROM gig WHERE gigID=New.gigID;
            SELECT capacity INTO venueCapacity FROM venue WHERE venueID=theVenueID;
            SELECT COUNT(*) INTO ticketsSold FROM ticket WHERE gigID=New.gigID;
            IF (ticketsSold >= venueCapacity) THEN RAISE EXCEPTION 'Can not sell any more tickets, at max capacity';
            END IF;
            IF NOT EXISTS (SELECT pricetype FROM gig_ticket WHERE gigID=New.gigID AND pricetype = New.pricetype)
            THEN RAISE EXCEPTION 'There is no gig with a matching ticket price type for the ticket you want to buy';
            END IF;
            RETURN NEW;
        END; $$;


CREATE TRIGGER checkTicketsTrigger BEFORE INSERT or UPDATE on ticket --check the unique ticketID don't exceed the venue size for gig
FOR EACH ROW
EXECUTE PROCEDURE checkTickets();

CREATE OR REPLACE FUNCTION checkGig_Ticket()
    returns TRIGGER language plpgsql
    AS $$
        BEGIN
            IF (New.price <=0 AND New.pricetype='A')
            THEN RAISE EXCEPTION 'Adult price of ticket can not be 0';
            END IF;
            RETURN NEW;
        END; $$;


CREATE TRIGGER checkGig_TicketTrigger BEFORE INSERT or UPDATE on gig_ticket --check the unique ticketID don't exceed the venue size for gig
FOR EACH ROW
EXECUTE PROCEDURE checkGig_Ticket();

CREATE OR REPLACE FUNCTION fillGapsDeletedActs()
    returns TRIGGER language plpgsql
    AS $$
        DECLARE rowRecord RECORD;
        BEGIN -- old is the just deleted act.
        --UPDATE SET duration less WHERE ontime is after 
            RAISE NOTICE 'After deleting from act_gig we are updating subsequent acts'; --not Working, new ontime and durations change
            UPDATE act_gig SET ontime = ontime-(Old.duration || ' minutes')::INTERVAL -- make the ontime of future acts move back.
            WHERE gigID = Old.gigID AND ontime > Old.ontime; --for acts of same gig and later act ontme
            -- ======================================
            RETURN OLD;
        END; $$;

--Here after every act is deleted, we have a trigger than moves ontime of later acts.
--If multiple act in same gig this still works as there will be multiple rows deleted so multiple calls of trigger.
CREATE TRIGGER fillGapsDeletedActsTrigger AFTER DELETE on act_gig
FOR EACH ROW
EXECUTE PROCEDURE fillGapsDeletedActs();

--OLD and New refer to before and after insertion/update/delete. Therefore Delete has no New as it is being deleted.
CREATE OR REPLACE FUNCTION checkBeforeDeletingAct() --Trigger works for cancelling gig notice
    returns TRIGGER language plpgsql
    AS $$
        BEGIN -- old is the just deleted act.
            RAISE NOTICE 'Checking before we delete this act_gig ';
            IF (isHeadlineAct(Old.gigID, Old.actID, Old.ontime)) --We want to be able to delete the headline act's previous acts that are not last
            --isHeadLineAct function works
            THEN --This is is cancelling the gig
                UPDATE ticket SET cost = 0 WHERE gigID = Old.gigID;
                UPDATE gig SET gigstatus='Cancelled' WHERE gigID = Old.gigID; --New.gigID
                RAISE NOTICE 'Act was the headline so cancelled Gig instead of just the act.';
                RETURN NULL; --0 rows deleted so we can then make a query for the cancelled gig based on the gigID
                -- ===================================================
            END IF;
            
            RETURN OLD;
        END; $$;

CREATE TRIGGER checkActToDeleteIsHeadline BEFORE DELETE on act_gig
FOR EACH ROW
EXECUTE PROCEDURE checkBeforeDeletingAct();
--Checked it changes the gigstatus when gig is cancelled when can not delete act. Should check when we can delete act.


















-- We need to sum the fee costs grouped by gigID. We could divide by how many tickets there are for a certain gigID


CREATE OR REPLACE FUNCTION amountTicketsForGig(theGigID INTEGER)
    returns INTEGER language plpgsql
    AS $$
        DECLARE
            ticket_count INTEGER;
        BEGIN
            SELECT COUNT(*) INTO ticket_count FROM ticket WHERE gigID = theGigID;
            IF (ticket_count = 0) THEN RETURN NULL;
            END IF;
            RETURN ticket_count;
        END;
    $$;

CREATE OR REPLACE FUNCTION amountUAForGig(theGigID INTEGER)
    returns INTEGER language plpgsql
    AS $$
        DECLARE
            act_count INTEGER;
        BEGIN
            SELECT COUNT(DISTINCT(actID)) INTO act_count FROM act_gig WHERE gigID = theGigID;
            IF (act_count = 0) THEN RETURN NULL;
            END IF;
            RETURN act_count;
        END;
    $$;



-- SELECT * from gig natural join act_gig Where gigID = 10;
-- -----------------------------VIEWS-------------------------------
--TASK 5
CREATE OR REPLACE VIEW view_ticketToSellToBreakEvenTest AS
SELECT G.gigID, SUM(UAG.fee)/COALESCE(amountTicketsForGig(G.gigID), 1) as total_fee, GT.price, V.hirecost, COALESCE(SUM(T.cost),0)/COALESCE(amountUAForGig(G.gigID), 1) as Money_from_Sold_Tickets,
CEILING(
    (COALESCE(SUM(UAG.fee)/COALESCE(amountTicketsForGig(G.gigID), 1),0)
    +V.hirecost-(COALESCE(SUM(T.cost),0))/COALESCE(amountUAForGig(G.gigID), 1))
    /GT.price
) as Tickets_to_Sell ---COALESCE(SUM(T.cost),0)

FROM gig G join gig_ticket GT ON G.gigID=GT.gigID
join venue V ON G.venueID = V.venueID 
LEFT OUTER join ticket T ON G.gigID=T.gigID 
join
    (Select DISTINCT ON (actID, gigID) gigID, actgigfee AS fee 
    from act_gig) UAG -- We need to sum the fees 
ON G.gigID = UAG.gigID
--WHERE T.pricetype = 'A'
GROUP BY G.gigID, GT.price, V.hirecost
ORDER BY G.gigID ASC;
--NEXT TIME TO AVOID THIS MESS HAVE DIFFERENT VIEWS THAT HOLD EACH COLLUMN MEANING WE CAN GROUP THE SUMS SEPERATELY BY DIFFERENT ATTRIBUTES. THEN HAVE ANOTHER VIEWS THAT COMBINES ALL COLLUMNS WE NEED.
--Do everything is different functions

CREATE OR REPLACE VIEW view_ticketToSellToBreakEven AS
SELECT G.gigID, CEILING(
    (COALESCE(SUM(UAG.fee)/COALESCE(amountTicketsForGig(G.gigID), 1),0)
    +V.hirecost-(COALESCE(SUM(T.cost),0))/COALESCE(amountUAForGig(G.gigID), 1))
    /GT.price
) as Tickets_to_Sell ---COALESCE(SUM(T.cost),0)

FROM gig G join gig_ticket GT ON G.gigID=GT.gigID
join venue V ON G.venueID = V.venueID 
LEFT OUTER join ticket T ON G.gigID=T.gigID 
join
    (Select DISTINCT ON (actID, gigID) gigID, actgigfee AS fee 
    from act_gig) UAG -- We need to sum the fees 
ON G.gigID = UAG.gigID
--WHERE T.pricetype = 'A'
GROUP BY G.gigID, GT.price, V.hirecost
ORDER BY G.gigID ASC;
--TASK 6




CREATE OR REPLACE VIEW viewHowManyTicketsSoldByYear AS
Select A.actname, Extract(Year From AG.Ontime)::VARCHAR AS theYear, Count(T.ticketID) as Total_Tickets_Sold
From act A Join act_gig AG On A.actId = AG.actId Join gig G ON G.gigID = AG.gigID JOIN ticket T On T.gigID = G.gigID
Where isHeadlineAct(G.gigID, AG.actID, AG.ontime) AND G.gigstatus != 'Cancelled'
Group By A.actName, theYear
ORDER BY A.actName;

CREATE OR REPLACE VIEW viewHowManyTicketsSoldTotals AS
Select A.actname, Count(T.ticketID) as Total_Tickets_Sold
From act A Join act_gig AG On A.actId = AG.actId Join gig G ON G.gigID = AG.gigID JOIN ticket T On T.gigID = G.gigID
Where isHeadlineAct(G.gigID, AG.actID, AG.ontime) AND G.gigstatus != 'Cancelled'
Group By A.actname
ORDER BY Total_Tickets_Sold ASC;



CREATE OR REPLACE FUNCTION ticketsForAllYears(theActname VARCHAR)
    returns INTEGER language plpgsql
    AS $$
        DECLARE
            ticket_count INTEGER;
        BEGIN
            Select Count(T.ticketID) INTO ticket_count
            FROM act A Join act_gig AG On A.actId = AG.actId Join gig G ON G.gigID = AG.gigID JOIN ticket T On T.gigID = G.gigID
            Where isHeadlineAct(G.gigID, A.actID, AG.ontime) AND G.gigstatus <> 'Cancelled' AND A.actname = theActname;
            RETURN ticket_count;
        END;
    $$;

CREATE OR REPLACE VIEW viewHowManyTicketsSold AS
(Select A.actname, 'Total' as theYear, Count(T.ticketID) as Total_Tickets_Sold, ticketsForAllYears(A.actname) as orderingCollumn
From act A Join act_gig AG On A.actId = AG.actId Join gig G ON G.gigID = AG.gigID JOIN ticket T On T.gigID = G.gigID
Where G.gigstatus <> 'Cancelled' AND isHeadlineAct(G.gigID, AG.actID, AG.ontime) --FOr the act_gig entry that is at 8pm
Group By A.actname
ORDER BY Total_Tickets_Sold ASC)
UNION ALL
(Select A.actname, Extract(Year From AG.Ontime)::VARCHAR AS theYear, Count(T.ticketID) as Total_Tickets_Sold, ticketsForAllYears(A.actname) as orderingCollumn
From act A Join act_gig AG On A.actId = AG.actId Join gig G ON G.gigID = AG.gigID JOIN ticket T On T.gigID = G.gigID
Where G.gigstatus <> 'Cancelled' AND isHeadlineAct(G.gigID, AG.actID, AG.ontime) --Here there are multiple act_gigs entries for the same act, as they perform twice.
Group By A.actName, theYear
ORDER BY A.actName
)
ORDER BY orderingCollumn, actName, theYear;
 --Select * from act_gig AG join gig G on AG.gigID=G.gigID join ticket T on T.gigID=G.gigID where actID=6 AND isHeadLineAct(AG.gigID, AG.actID) AND G.gigstatus <> 'Cancelled';  
 -- Select * from act_gig AG join gig G on AG.gigID=G.gigID join ticket T on T.gigID=G.gigID where actID=6 AND G.gigstatus <> 'Cancelled' AND EXTRACT(YEAR FROM AG.ontime)=2017; 
--Have an idea. Have another collumn which is the total amount of tickets sold by that group for every row. Call this collumn X.
--Then order by Collumn X, ActName, year.

--Task 7
--Need View that is gigHeadLiners.
CREATE OR REPLACE VIEW gigheadliners AS --A join between the different gigs and the headLiners who performed there
    SELECT A.actname as HeadLineName, G.gigID, EXTRACT(YEAR FROM AG.ontime) as perfYear
    FROM act A join act_gig AG on A.actID=AG.actID JOIN gig G on G.gigID = AG.gigID
    WHERE isHeadLineAct(AG.gigID, AG.actID, AG.ontime);

CREATE OR REPLACE VIEW REGULARS AS(
    SELECT table1.act, COALESCE(name, '[None]') as Customer_Name  FROM
        (SELECT act, name, sum(theCount) as visitedYears FROM --table of customers and how many times they visited an act in unique years
            (SELECT gigHeadliners.HeadlineName AS act, gigHeadliners.perfyear as theYear, ticketbuyer.customername as name, COUNT(customeremail) as theCount FROM
                ((SELECT DISTINCT gigID, customeremail, customername FROM ticket) AS ticketbuyer FULL OUTER JOIN gigHeadLiners on ticketbuyer.gigID=gigHeadliners.gigID)
                GROUP BY (act, theYear, name) ORDER BY HeadlineName, theCount DESC
            ) as mytable group by(act,name)
        ) AS table1
        LEFT JOIN(
            SELECT HeadlineName as act, Count(DISTINCT perfyear) as performedYears from gigHeadliners group by headlinename --table counts how years the act does a performance
        ) AS table2 on table1.act=table2.act 
    WHERE(visitedYears=performedYears) OR (visitedYears=0)
    ORDER BY act ASC, visitedYears DESC, Customer_Name); --was origoanlly desc
--Needs to 

/*
SELECT table1.act, COALESCE(name, '[None]') as Customer_Name  FROM
        (SELECT act, name, sum(theCount) as visitedYears FROM --table of customers and how many times they visited an act in unique years
            (SELECT gigHeadliners.HeadlineName AS act, gigHeadliners.perfyear as theYear, ticketbuyer.customername as name, COUNT(cusomername) as theCount FROM
                ((SELECT DISTINCT gigID, customername FROM ticket) AS ticketbuyer FULL OUTER JOIN gigHeadLiners on ticketbuyer.gigID=gigHeadliners.gigID)
                GROUP BY (act, theYear, name) ORDER BY HeadlineName, theCount DESC
            ) as something group by(act,name)
        ) AS table1
        LEFT JOIN(
            SELECT HeadlineName as act, Count(DISTINCT perfyear) as performedYears from gigHeadliners group by headlinename --table counts how years the act does a performance
        ) AS table2 on table1.act=table2.act 
    WHERE(visitedYears=performedYears) OR (visitedYears=0)
    ORDER BY act ASC, visitedYears DESC, Customer_Name); --was origoanlly desc
*/




--Task 8: get act data in a with clause.
CREATE OR REPLACE VIEW EconomicGigs AS(
    
    WITH ActDataCTE AS(
        SELECT act.actname, act.standardfee,
        (Select AVG(ticket.cost) FROM ticket WHERE ticket.gigID IN (Select gigID FROM gig where gigstatus='GoingAhead')) AS averagetkt --This is the average ticket cost
    From act 
    )

    SELECT v.venuename, ad.actname, CEILING((v.hirecost+ad.standardfee) / ad.averagetkt) AS tickets_required
    FROM venue v INNER JOIN ActDataCTE ad ON CEILING((v.hirecost+ad.standardfee) / ad.averagetkt) < v.capacity
    ORDER BY v.venuename, tickets_required DESC
);
