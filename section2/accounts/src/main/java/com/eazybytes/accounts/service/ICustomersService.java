package com.eazybytes.accounts.service;

import com.eazybytes.accounts.dto.CustomerDetailsDto;

public interface ICustomersService {

    /**
     * @param mobileNumber the customer's mobile number
     * @return the customer with their account, loan and card details
     */
    CustomerDetailsDto fetchCustomerDetails(String mobileNumber);
}
