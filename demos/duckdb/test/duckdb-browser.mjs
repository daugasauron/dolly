// DuckDB in default, as a person installs it: SQL straight over files. A CSV of orders and a JSON
// array of customers are joined with a Parquet file of products, which DuckDB writes from a CSV
// and whose footer's schema it reads back; a SQLite database is attached and joined too, and the
// result is written as an Excel workbook and read back.
// Usage: [DOLLY_BROWSER=firefox] node demos/duckdb/test/duckdb-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest, writeCommand } from "../../browser.mjs";

const orders = "order_id,customer,product,quantity\n1,c1,p1,3\n2,c2,p2,1\n3,c1,p3,2\n4,c3,p1,5\n5,c2,p3,4";
const customers = '[{"id": "c1", "name": "Aiko", "city": "Osaka"}, {"id": "c2", "name": "Ben", "city": "Leeds"}, ' +
  '{"id": "c3", "name": "Chiara", "city": "Turin"}]';
const products = "id,name,price\np1,tea,4.5\np2,kettle,30\np3,cups,12.25";
const sql = text => `duckdb -csv -noheader -c "${text}"`;
const lines = (command, expected) => `test "$(${command})" = "$(printf '%s\\n' ${expected.map(line => `'${line}'`).join(" ")})"`;

for (const browser of browsers) {
  await demoTest("duckdb", { image: "default", timeout: 900_000, browser }, async ({ open }) => {
    const { run } = await open();
    await run("amy install duckdb");
    await run(`mkdir /tmp/data && cd /tmp/data && ${writeCommand("orders.csv", orders)} && ` +
      `${writeCommand("customers.json", customers)} && ${writeCommand("products.csv", products)}`);
    await run(`cd /tmp/data && ${sql("copy (from 'products.csv') to 'products.parquet' (format parquet)")}`);
    // The Parquet file's schema, as its footer says it.
    await run(`cd /tmp/data && ${lines(sql("select name, type from parquet_schema('products.parquet') " +
      "where name <> 'duckdb_schema' order by name"), ["id,BYTE_ARRAY", "name,BYTE_ARRAY", "price,DOUBLE"])}`);
    // A SQLite database, attached: its table joined with the CSV.
    await run("amy install sqlite");
    await run(`cd /tmp/data && sqlite3 shop.sqlite "create table discount(customer text, percent integer); ` +
      `insert into discount values ('c1', 10), ('c2', 0), ('c3', 50)" && ` +
      lines(sql("attach 'shop.sqlite' as shop (type sqlite); select o.customer, sum(o.quantity) * (100 - d.percent) / 100 " +
        "from 'orders.csv' o join shop.discount d using (customer) group by o.customer, d.percent order by o.customer"),
      ["c1,4.5", "c2,5.0", "c3,2.5"]));
    // The three files in one query: what each city's customers spent.
    await run(`cd /tmp/data && ${lines(sql("select c.city, sum(o.quantity * p.price) from 'orders.csv' o " +
      "join 'customers.json' c on c.id = o.customer join 'products.parquet' p on p.id = o.product " +
      "group by c.city order by c.city"), ["Leeds,79.0", "Osaka,38.0", "Turin,22.5"])}`);
    // The same totals as an Excel workbook, which read_xlsx reads back.
    await run(`cd /tmp/data && ${sql("copy (select c.city, sum(o.quantity * p.price) as spent from 'orders.csv' o " +
      "join 'customers.json' c on c.id = o.customer join 'products.parquet' p on p.id = o.product " +
      "group by c.city order by c.city) to 'spent.xlsx' (format xlsx, header true)")} && ` +
      lines(sql("select city, spent from read_xlsx('spent.xlsx') order by city"), ["Leeds,79.0", "Osaka,38.0", "Turin,22.5"]));
  });
}
