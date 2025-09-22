import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.sql.Savepoint;
import java.sql.PreparedStatement;
import java.sql.ResultSet;



import java.io.IOException;
import java.util.Properties;

import java.time.LocalDateTime;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.Vector;

public class GigSystem {

    public static void main(String[] args) {

        // You should only need to fetch the connection details once
        // You might need to change this to either getSocketConnection() or getPortConnection() - see below
        Connection conn = getSocketConnection();

        boolean repeatMenu = true;
        
        while(repeatMenu){
            System.out.println("_________________________");
            System.out.println("________GigSystem________");
            System.out.println("_________________________");
            System.out.println("1: Task 1");
            System.out.println("2: Task 2");
            System.out.println("2: Task 2B");
            
            System.out.println("q: Quit");

            String menuChoice = readEntry("Please choose an option: ");

            if(menuChoice.length() == 0){
                //Nothing was typed (user just pressed enter) so start the loop again
                continue;
            }
            char option = menuChoice.charAt(0);

            /**
             * If you are going to implement a menu, you must read input before you call the actual methods
             * Do not read input from any of the actual task methods
             */
            switch(option){
                case '1':
                task1(conn, Integer.parseInt("11"));
                    break;

                case '2':
                //task2(conn, "Big Hall",  );
                    break;
                case '3':
                
                    break;
                case '4':
                    break;
                case '5':
                    break;
                case '6':
                    break;
                case '7':
                    break;
                case '8':
                    break;
                case 'q':
                    repeatMenu = false;
                    break;
                default: 
                    System.out.println("Invalid option");
            }
        }
    }

    /*
     * You should not change the names, input parameters or return types of any of the predefined methods in GigSystem.java
     * You may add extra methods if you wish (and you may overload the existing methods - as long as the original version is implemented)
     */

    public static String[][] task1(Connection conn, int gigID){
        String selectQuery = "SELECT act.actname as Act_Name, act_gig.ontime::time"
        + " as On_Time, act_gig.ontime::time + (act_gig.duration || ' minutes')::INTERVAL as Off_Time FROM act natural"
        + " join act_gig where act_gig.gigID = ? ORDER BY ontime";
        
        try{
            PreparedStatement preparedStatement = conn.prepareStatement(selectQuery);
            preparedStatement.setInt(1, gigID);
            ResultSet actLineUp = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(actLineUp);
            System.out.println("Here is the table of new actlineup");
            printTable(result);
            preparedStatement.close();
            actLineUp.close();
            return result;
        }catch (SQLException e){
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }
    /*
     Can assume the act is already in act table.
     Can assume the venue is already in venue table. First put in gig then get the gigid to get back the act.
     Each gig has multiple acts. Remember
     */
    public static void task2(Connection conn, String venue, String gigTitle, LocalDateTime gigStart, int adultTicketPrice, ActPerformanceDetails[] actDetails){
        System.out.println(actDetails);
        String[][] venueStringArray = task2helper(conn, "venueID", "venue", "venuename", venue);
        System.out.println("venueStringArray: "+venueStringArray);
        System.out.println("--------------------------");
        int venueID = 999;
        venueID = Integer.parseInt(venueStringArray[0][0]);
        System.out.println("Venue ID "+venueID);
        if(venueID == 999){
            System.out.println("There is no venueID in the database of this name");
            return;
        }
        String insertGig = "Insert INTO gig(venueid, gigtitle, gigdatetime) VALUES (?,?,?) RETURNING gigID";
        String insertGig_Ticket = "Insert INTO gig_ticket(gigID, pricetype, price) VALUES (?,?,?)";
        String insertAct_gig = "Insert INTO act_gig(actID, gigID, actgigfee, ontime, duration) VALUES (?,?,?,?,?)";
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            
            beginSave = conn.setSavepoint();
            PreparedStatement insertGigPS = conn.prepareStatement(insertGig);
            try{  
                insertGigPS.setInt(1, venueID);
            }catch(Exception e){
                insertGigPS.setNull(1,Types.INTEGER);
            }try{  
                insertGigPS.setString(2, gigTitle);
            }catch(Exception e){
                insertGigPS.setNull(2,Types.VARCHAR);
            }try{  
                insertGigPS.setObject(3, gigStart);
            }catch(Exception e){
                insertGigPS.setNull(3,Types.TIMESTAMP);
            }
            int generatedGigID = 999;
            ResultSet resultSet = insertGigPS.executeQuery();

            if (resultSet.next()) {
                generatedGigID = resultSet.getInt(1);
                System.out.println("Generated ID: " + generatedGigID);
                // Use the generatedId as needed
            }
            resultSet.close();
            
        
            //conn.commit();

            //String[][] gigIDStringArray = task2helper(conn, "gigID", "gig", "gigtitle", gigTitle);
            //int gigID = Integer.parseInt(gigIDStringArray[0][0]);

            PreparedStatement insertGig_ticketPS = conn.prepareStatement(insertGig_Ticket);
            try{  
                insertGig_ticketPS.setInt(1, generatedGigID);
            }catch(Exception e){
                insertGig_ticketPS.setNull(1,Types.INTEGER);
            }try{  
                insertGig_ticketPS.setString(2, "A"); //pricetype
            }catch(Exception e){
                insertGig_ticketPS.setNull(2,Types.VARCHAR);
            }try{  
                insertGig_ticketPS.setInt(3, adultTicketPrice);
            }catch(Exception e){
                insertGig_ticketPS.setNull(3,Types.INTEGER);
            }
            int gig_TicketsCount = insertGig_ticketPS.executeUpdate();


            PreparedStatement insertAct_gigPS = conn.prepareStatement(insertAct_gig);
            for(int i = 0; i<actDetails.length; i++){ //each loop is an act.
                ActPerformanceDetails singularActDetails = actDetails[i];
                try{  
                    insertAct_gigPS.setInt(1, singularActDetails.getActID());
                }catch(Exception e){
                    insertAct_gigPS.setNull(1,Types.INTEGER);
                }try{
                    insertAct_gigPS.setInt(2, generatedGigID);
                }catch(Exception e){
                    insertAct_gigPS.setNull(2,Types.INTEGER);
                }try{  
                    insertAct_gigPS.setInt(3, singularActDetails.getFee());
                }catch(Exception e){
                    insertAct_gigPS.setNull(3,Types.INTEGER);
                }try{  
                    insertAct_gigPS.setObject(4, singularActDetails.getOnTime());
                }catch(Exception e){
                    insertAct_gigPS.setNull(4,Types.TIMESTAMP);
                }try{  
                    insertAct_gigPS.setInt(5, singularActDetails.getDuration());
                }catch(Exception e){
                    insertAct_gigPS.setNull(5,Types.INTEGER);
                }
                insertAct_gigPS.addBatch(); //we are adding this statement into our batch when we will execute every batch indivisually
            }
            int[] act_gigCounts = insertAct_gigPS.executeBatch();

            int totalAdded = 0;
            for(int i = 0; i < act_gigCounts.length; i++){
                totalAdded += act_gigCounts[i];
            }
            
            conn.commit();
            conn.setAutoCommit(true);
            System.out.println("Added " + totalAdded + " rows to act_gig table");
            insertAct_gigPS.close();
            
            //System.out.println("Added " + updateCounts + " rows to Gig table");
            insertGigPS.close();

            System.out.println("Added " + gig_TicketsCount + " rows to gig_ticket table");
            insertGig_ticketPS.close();

        }catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on

            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
    }

    public static String[][] task2helper(Connection conn, String attribute, String table, String whereAttribute, String whereValue){
        String selectQuery = "SELECT " + attribute + " FROM " + table + " WHERE " + whereAttribute + " = ?";
        System.out.println("Select query: " + selectQuery);
        try{
            PreparedStatement preparedStatement = conn.prepareStatement(selectQuery);
            preparedStatement.setString(1, whereValue);
            ResultSet ResultSet = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(ResultSet);
            System.out.println("THe result table we are returning:");
            System.out.println(result);
            printTable(result);
            preparedStatement.close();
            ResultSet.close();
            return result;
        }catch (SQLException e){
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

    public static void task3(Connection conn, int gigid, String name, String email, String ticketType){
        //Or make it so when we insert into ticket table
        String[][] priceTypeStringArray = task2helper(conn, "pricetype", "gig_ticket", "gigID", gigid); //This will have multiple price types
        System.out.println("--------------------------");
        String priceType = "Error";
        priceType = priceTypeStringArray[0][0];
        System.out.println("Price Type "+priceType);
        if(priceType == "Error"){
            System.out.println("There is no priceType in the database for this GigID"); //This also covers the case of the Gig it self not existing either
            return;
        }
        String[][] priceStringArray = task2helper(conn, "price", "gig_ticket", "gigID", gigid);
        System.out.println("--------------------------");
        int price = 999999;
        price = Integer.parseInt(priceStringArray[0][0]);
        System.out.println("Price Type "+priceType);
        if(price == 999999){
            System.out.println("There is no price in the database for this GigID");
            return;
        }
        String insertTicket = "INSERT INTO ticket (gigID, pricetype, cost, customername, customeremail) VALUES (?,?,?,?,?)"; //cost wil have to come from a query
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement insertTicketPS = conn.prepareStatement(insertTicket);
            try{  
                insertTicketPS.setInt(1, gigid);
            }catch(Exception e){
                insertTicketPS.setNull(1,Types.INTEGER);
            }try{  
                insertTicketPS.setString(2, ticketType);
            }catch(Exception e){
                insertTicketPS.setNull(2,Types.VARCHAR);
            }try{  
                insertTicketPS.setInt(3, price);
            }catch(Exception e){
                insertTicketPS.setNull(3,Types.INTEGER);
            }try{  
                insertTicketPS.setString(4, name);
            }catch(Exception e){
                insertTicketPS.setNull(4,Types.VARCHAR);
            }try{  
                insertTicketPS.setString(5, email);
            }catch(Exception e){
                insertTicketPS.setNull(5,Types.VARCHAR);
            }
            int TicketCount = insertTicketPS.executeUpdate();
            conn.setAutoCommit(true);
            System.out.println("Added " + TicketCount + " rows to ticket table");
            insertTicketPS.close();
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on

            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }

    }
    //need to return the new line up
    public static String[][] task4(Connection conn, int gigID, String actName){
        String[][] actIDStringArray = task2helper(conn, "actID", "act", "actname", actName);
        System.out.println("actIDStringArray: "+actIDStringArray);
        System.out.println("--------------------------");
        int actID = 9999;
        actID = Integer.parseInt(actIDStringArray[0][0]);
        System.out.println("Act ID "+actID);
        if(actID == 9999){
            System.out.println("There is no actID in the database for this name");
            return null;
        }
        String deleteAct = "DELETE FROM act_gig WHERE actID = ? AND gigID = ?";
        //DELETE FROM act_gig WHERE actID = 2 AND gigID = 1;
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement deleteActPS = conn.prepareStatement(deleteAct);
            try{  
                deleteActPS.setInt(1, actID);
            }catch(Exception e){
                deleteActPS.setNull(1,Types.INTEGER);
            }try{  
                deleteActPS.setInt(2, gigID);
            }catch(Exception e){
                deleteActPS.setNull(2,Types.INTEGER);
            }
            int deletedActCount = deleteActPS.executeUpdate();
            deleteActPS.close();
            if(deletedActCount > 0){
                String[][] newLineup = task1(conn, gigID);
                conn.setAutoCommit(true);
                System.out.println("Deleted " + deletedActCount + " rows from act_gig table, so here is the new actLineup");

                return newLineup;
            } else {
                String[][] emailAdresses = task4emails(conn, gigID); //emailadresses of those who have tickets to the cancelled gig
                //System.out.println(emailAdresses);
                conn.setAutoCommit(true);
                System.out.println("Deleted " + deletedActCount + " rows from act_gig table, so we Needed to cancel A gig and should return 2d array of emails.");
                return emailAdresses;
            }

        
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on

            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

    public static String[][] task5(Connection conn){
        String queryString = "SELECT * from view_ticketToSellToBreakEven";
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement preparedStatement = conn.prepareStatement(queryString);
            
            ResultSet ticketsNeededResultSet = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(ticketsNeededResultSet);
            printTable(result);


            conn.setAutoCommit(true);
            preparedStatement.close();
            ticketsNeededResultSet.close();
            return result;
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on
            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }
    
    public static String[][] task6(Connection conn){
        String queryString = "SELECT actname, theyear, total_tickets_sold from viewHowManyTicketsSold";
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement preparedStatement = conn.prepareStatement(queryString);
            
            ResultSet ticketsNeededResultSet = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(ticketsNeededResultSet);
            printTable(result);
            conn.setAutoCommit(true);
            preparedStatement.close();
            ticketsNeededResultSet.close();
            return result;
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on
            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

    public static String[][] task7(Connection conn){
        String queryString = "SELECT * from Regulars";
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement preparedStatement = conn.prepareStatement(queryString);
            
            ResultSet regularCustomersRS = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(regularCustomersRS);
            printTable(result);
            conn.setAutoCommit(true);
            preparedStatement.close();
            regularCustomersRS.close();
            return result;
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on
            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

    public static String[][] task8(Connection conn){
        String queryString = "SELECT * from EconomicGigs";
        Savepoint beginSave = null;
        try{
            conn.setAutoCommit(false);
            beginSave = conn.setSavepoint();
            PreparedStatement preparedStatement = conn.prepareStatement(queryString);
            
            ResultSet economicGigsRS = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(economicGigsRS);
            printTable(result);
            conn.setAutoCommit(true);
            preparedStatement.close();
            economicGigsRS.close();
            return result;
        } catch(SQLException e){
            try {
                conn.rollback(beginSave);
                conn.setAutoCommit(true); //after we have rolled back to the beggining we turn auto commit back on
            } catch (SQLException e1) {
                e1.printStackTrace();
            } //need to ensure if any error we roll back to the first save
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

   

    /**
     * Prompts the user for input
     * @param prompt Prompt for user input
     * @return the text the user typed
     */

    private static String readEntry(String prompt) {
        
        try {
            StringBuffer buffer = new StringBuffer();
            System.out.print(prompt);
            System.out.flush();
            int c = System.in.read();
            while(c != '\n' && c != -1) {
                buffer.append((char)c);
                c = System.in.read();
            }
            return buffer.toString().trim();
        } catch (IOException e) {
            return "";
        }

    }
     
    /**
    * Gets the connection to the database using the Postgres driver, connecting via unix sockets
    * @return A JDBC Connection object
    */
    public static Connection getSocketConnection(){
        Properties props = new Properties();
        props.setProperty("socketFactory", "org.newsclub.net.unix.AFUNIXSocketFactory$FactoryArg");
        props.setProperty("socketFactoryArg",System.getenv("HOME") + "/cs258-postgres/postgres/tmp/.s.PGSQL.5432");
        Connection conn;
        try{
          conn = DriverManager.getConnection("jdbc:postgresql://localhost/cwk", props);
          return conn;
        }catch(Exception e){
            e.printStackTrace();
        }
        return null;
    }

    /**
     * Gets the connection to the database using the Postgres driver, connecting via TCP/IP port
     * @return A JDBC Connection object
     */
    public static Connection getPortConnection() {
        
        String user = "postgres";
        String passwrd = "password";
        Connection conn;

        try {
            Class.forName("org.postgresql.Driver");
        } catch (ClassNotFoundException x) {
            System.out.println("Driver could not be loaded");
        }

        try {
            conn = DriverManager.getConnection("jdbc:postgresql://127.0.0.1:5432/cwk?user="+ user +"&password=" + passwrd);
            return conn;
        } catch(SQLException e) {
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
            System.out.println("Error retrieving connection");
            return null;
        }
    }

    public static String[][] convertResultToStrings(ResultSet rs){
        Vector<String[]> output = null;
        String[][] out = null;
        try {
            int columns = rs.getMetaData().getColumnCount();
            output = new Vector<String[]>();
            int rows = 0;
            while(rs.next()){
                String[] thisRow = new String[columns];
                for(int i = 0; i < columns; i++){
                    thisRow[i] = rs.getString(i+1);
                }
                output.add(thisRow);
                rows++;
            }
            // System.out.println(rows + " rows and " + columns + " columns");
            out = new String[rows][columns];
            for(int i = 0; i < rows; i++){
                out[i] = output.get(i);
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return out;
    }

    public static void printTable(String[][] out){
        int numCols = out[0].length;
        int w = 20;
        int widths[] = new int[numCols];
        for(int i = 0; i < numCols; i++){
            widths[i] = w;
        }
        printTable(out,widths);
    }

    public static void printTable(String[][] out, int[] widths){
        for(int i = 0; i < out.length; i++){
            for(int j = 0; j < out[i].length; j++){
                System.out.format("%"+widths[j]+"s",out[i][j]);
                if(j < out[i].length - 1){
                    System.out.print(",");
                }
            }
            System.out.println();
        }
    }



    public static String[][] task2helper(Connection conn, String attribute, String table, String whereAttribute, Integer whereValue){
        String selectQuery = "SELECT " + attribute + " FROM " + table + " WHERE " + whereAttribute + " = ?";
        System.out.println("Select query: " + selectQuery);
        try{
            PreparedStatement preparedStatement = conn.prepareStatement(selectQuery);
            preparedStatement.setInt(1, whereValue);
            ResultSet ResultSet = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(ResultSet);
            System.out.println("THe result table we are returning:");
            System.out.println(result);
            printTable(result);
            preparedStatement.close();
            ResultSet.close();
            return result;
        }catch (SQLException e){
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

    public static String[][] task4emails(Connection conn, int gigID){
        String selectQuery = "SELECT DISTINCT customeremail FROM ticket WHERE gigID=? ORDER BY customeremail ASC";
        
        try{
            PreparedStatement preparedStatement = conn.prepareStatement(selectQuery);
            preparedStatement.setInt(1, gigID);
            ResultSet emailsRS = preparedStatement.executeQuery();
            String[][] result = convertResultToStrings(emailsRS);
            System.out.println("Here is the table of emails");
            printTable(result);
            preparedStatement.close();
            emailsRS.close();
            return result;
        }catch (SQLException e){
            System.err.format("SQL State: %s\n%s\n", e.getSQLState(), e.getMessage());
            e.printStackTrace();
        }
        return null;
    }

}